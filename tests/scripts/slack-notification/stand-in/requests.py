"""Stand-in of the requests module for the test of deploy/slack-notification.py (see ../test.sh), nothing is sent.

STAND_IN_SLACK sets the answer of Slack: ok, not-ok, no-ts, not-json, exception (a requests exception), runtime-error
(an exception the script does not expect). STAND_IN_GITLAB sets the answer of the GitLab API: ok, 401-object, empty-list,
exception. The exceptions quote the headers of the request, as the tokens could get into a message. Every request is
recorded in STAND_IN_RECORD: "GET <url>" or "POST <url> <thread_ts or -> <text, its line breaks written as \\n>".
"""
import os


class RequestException(IOError):
    pass


class ConnectionError(RequestException):
    pass


class Response:
    def __init__(self, status_code, body):
        self.status_code = status_code
        self.body = body

    def json(self):
        if isinstance(self.body, str):
            raise ValueError('Expecting value: line 1 column 1 (char 0)')

        return self.body


def record(line):
    with open(os.environ['STAND_IN_RECORD'], 'a') as record_file:
        record_file.write(line + '\n')


def post(url, json=None, headers=None, timeout=None):
    record(f"POST {url} {json.get('thread_ts', '-')} " + json['text'].replace('\n', '\\n'))
    answer = os.environ.get('STAND_IN_SLACK', 'ok')

    if answer == 'exception':
        raise ConnectionError(f"Failed to connect with the headers {headers}")
    if answer == 'runtime-error':
        raise RuntimeError(f"Unexpected failure with the headers {headers}")
    if answer == 'not-ok':
        return Response(200, {'ok': False, 'error': 'channel_not_found'})
    if answer == 'no-ts':
        return Response(200, {'ok': True})
    if answer == 'not-json':
        return Response(502, '<html>Bad Gateway</html>')

    return Response(200, {'ok': True, 'ts': '1234567890.000100'})


def get(url, headers=None, timeout=None):
    record(f"GET {url}")
    answer = os.environ.get('STAND_IN_GITLAB', 'ok')

    if answer == 'exception':
        raise ConnectionError(f"Failed to connect with the headers {headers}")
    if answer == '401-object':
        return Response(401, {'message': '401 Unauthorized'})
    if answer == 'empty-list':
        return Response(200, [])

    return Response(200, [{'sha': os.environ.get('STAND_IN_DEPLOYED_SHA', 'HEAD~1')}])
