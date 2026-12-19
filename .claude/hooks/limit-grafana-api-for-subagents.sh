#!/bin/bash
# PreToolUse hook on mcp__grafana__grafana_api_request (see .claude/settings.json).
#
# The tool sends any HTTP request to the Grafana API. The main conversation is left free (Claude Code puts
# `agent_id` into the hook input only inside a subagent, https://code.claude.com/docs/en/hooks.md, "Common input
# fields"). A subagent may only read:
#   - GET, or no method (the default is GET);
#   - POST to /api/ds/query, and POST to /api/datasources/proxy/... that ends in /_search, /_msearch, /_count
#     or /_field_caps (queries of a datasource, Elasticsearch in particular, which change nothing).
# Every other method and endpoint is blocked, and so is a path with `..` or an encoded slash, dot or percent sign,
# an endpoint that does not start with a single `/`, and a header that overrides the method. The method is
# compared case-insensitively.
#
# Exit 2 with the message on stderr denies the call; every other result lets it through, so a failure of this
# script never blocks the main conversation. The parsing uses python3 when there is one and falls back to a
# conservative text match of the raw input when there is not (or when python3 fails): every method that is not
# GET is blocked for a subagent.

input=$(cat)

message() {
    {
        echo "Blocked: a subagent may only read from Grafana through \`grafana_api_request\`. $1"
        echo "Allowed: GET (or no method) on any endpoint, and POST only to /api/ds/query or to"
        echo "/api/datasources/proxy/<...> ending in /_search, /_msearch, /_count or /_field_caps (datasource"
        echo "queries, Elasticsearch included). The path may not hold \`..\` or an encoded slash, and the endpoint"
        echo "must start with a single \`/\`. Nothing in Grafana may be created, changed or deleted by an agent that"
        echo "only investigates; report to the main conversation what you wanted to change."
        echo "(Hook: .claude/hooks/limit-grafana-api-for-subagents.sh)"
    } >&2
}

read -r -d '' PY <<'PYEOF'
import json
import re
import sys

POST_SUFFIXES = ('/_search', '/_msearch', '/_count', '/_field_caps')
OVERRIDE_HEADERS = ('x-http-method-override', 'x-method-override', 'x-http-method')


def judge(tool_input):
    """None when a subagent may send this request, else the reason it may not."""
    endpoint = tool_input.get('endpoint')
    method = tool_input.get('method')
    if not isinstance(endpoint, str) or not endpoint.startswith('/') or endpoint.startswith('//'):
        return 'The endpoint must be a string that starts with a single "/".'
    if method is None or method == '':
        method = 'GET'
    if not isinstance(method, str):
        return 'The method is not a string.'
    method = method.strip().upper()
    headers = tool_input.get('headers')
    if isinstance(headers, dict):
        for key in headers:
            if str(key).strip().lower() in OVERRIDE_HEADERS:
                return 'A header that overrides the HTTP method is not allowed.'
    path = endpoint.split('?', 1)[0].split('#', 1)[0]
    if '..' in path or re.search(r'%(2f|5c|2e|25)', path, re.IGNORECASE) or '\\' in path:
        return 'The path holds "..", a backslash or an encoded slash, dot or percent sign.'
    if method == 'GET':
        return None
    if method != 'POST':
        return 'The method %s is not allowed.' % method
    if path == '/api/ds/query':
        return None
    if path.startswith('/api/datasources/proxy/') and path.endswith(POST_SUFFIXES):
        return None
    return 'POST to %s is not allowed.' % path


try:
    data = json.load(sys.stdin)
    if data.get('agent_id'):
        reason = judge(data.get('tool_input') or {})
        if reason:
            print(reason)
except Exception:
    sys.exit(3)
PYEOF

reason=''
status=1
if command -v python3 > /dev/null 2>&1; then
    reason=$(printf '%s' "$input" | python3 -I -c "$PY" 2> /dev/null)
    status=$?
fi

if [ "$status" -ne 0 ]; then
    # No python3, or it failed: a text match of the raw JSON. Only a subagent (non-empty agent_id) is looked at;
    # it is blocked when any "method" value in the input is not GET (a method inside a body string is escaped
    # and does not match, so this errs toward blocking only for a real method key).
    reason=''
    if printf '%s' "$input" | grep -Eq '"agent_id"[[:space:]]*:[[:space:]]*"[^"]'; then
        if printf '%s' "$input" | grep -Eo '"method"[[:space:]]*:[[:space:]]*("[^"]*"|[^,}[:space:]]*)' 2> /dev/null |
            grep -Eqiv '"method"[[:space:]]*:[[:space:]]*"get"$'; then
            reason='The call could not be checked (no python3, or the check failed), and a method other than GET is present.'
        fi
    fi
fi

if [ -n "$reason" ]; then
    message "$reason"
    exit 2
fi
exit 0
