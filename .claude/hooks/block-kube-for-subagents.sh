#!/bin/bash
# PreToolUse hook on Bash (see .claude/settings.json).
#
# Denies a Bash call that would run `kubectl` or `helm` when the call comes from a subagent. The main
# conversation is left free. Claude Code puts `agent_id` into the hook input only inside a subagent
# (https://code.claude.com/docs/en/hooks.md, "Common input fields").
#
# One exception: the subagent whose `agent_type` is exactly `deployment-k8s-researcher` (the `name` of its
# definition in .claude/agents/) may run read-only `kubectl`. Every `kubectl` invocation of the command (also
# inside $(...), `bash -c`, pipes) must be on the allow-list in the Python part below, and `helm` stays blocked.
# What the allow-list does not name is blocked, and so is what the scanner cannot read with confidence (an
# argument built by a variable, a glob, a brace or a substitution, arguments that come from `xargs`).
#
# Exit 2 with the message on stderr denies the call; every other result lets it through, so a failure of
# this script never blocks an unrelated call. The parsing uses python3 when there is one and falls back to
# a conservative text match of the raw input when there is not (or when python3 fails); the exception for
# the researcher does not apply in the fallback.

input=$(cat)

message() {
    {
        echo "Blocked: a subagent may not run \`$1\` in this repository."
        echo "The kubeconfig of a developer's machine may point at a production cluster, and the tests in the"
        echo "container use a stand-in \`kubectl\` (tests/lib/deploy-simulation/bin/kubectl), so the real programs"
        echo "are never needed here. Run the test scenarios instead (the docker command in CLAUDE.md, \`Common"
        echo "Commands\`), or report to the main conversation what you wanted to check and let it run the command."
        echo "Only the deployment-k8s-researcher agent may read from a cluster, with the read-only \`kubectl\`"
        echo "commands this hook allows it."
        echo "(Hook: .claude/hooks/block-kube-for-subagents.sh)"
    } >&2
}

researcher_message() {
    {
        echo "Blocked for deployment-k8s-researcher: $1"
        echo "This agent may run read-only \`kubectl\` only, and \`helm\` never. Allowed subcommands: get, describe,"
        echo "explain, api-resources, api-versions, version, top, auth can-i, config current-context,"
        echo "config get-contexts, cluster-info (not \`cluster-info dump\`). Allowed flags: --context, -n/--namespace,"
        echo "-A, --request-timeout, --kubeconfig, -v and the output and selector flags of those subcommands"
        echo "(-o, -l, --field-selector, --sort-by, ...). Never allowed: the resource kind Secret in any spelling,"
        echo "--as, --as-group, --as-uid, --token, --raw, --server/-s, --user, --cluster, --username, --password,"
        echo "-f, logs, exec, cp, port-forward, proxy, attach, debug, run, config view and every command that"
        echo "changes something. Write positional arguments (kinds, names) literally, without variables, globs,"
        echo "braces or substitutions; \`xargs kubectl\` is blocked. Report what you wanted to check; do not work"
        echo "around this block."
        echo "(Hook: .claude/hooks/block-kube-for-subagents.sh)"
    } >&2
}

read -r -d '' PY <<'PYEOF'
import json
import re
import sys

MAX_DEPTH = 6
PROGRAMS = ('kubectl', 'helm')
ASSIGN = re.compile(r'^[A-Za-z_][A-Za-z0-9_]*\+?=')
REDIR = re.compile(r'^[0-9]*(<|>|&>)')
REDIR_ALONE = re.compile(r'^[0-9]*(<|>|>>|&>|>&)$')
SKIP_WORDS = {'if', 'then', 'else', 'elif', 'do', 'while', 'until', '!', '{', '}', 'coproc'}
SHELLS = {'bash', 'sh', 'zsh', 'dash', 'ksh', 'ash'}
# program -> options that take a separate argument
WRAPPERS = {
    'sudo': {'-u', '-g', '-h', '-p', '-C', '-D', '-R', '-T', '-U', '-r', '-t', '--user', '--group'},
    'doas': {'-u', '-C'},
    'env': {'-u', '-C', '-S', '--unset', '--chdir'},
    'xargs': {'-I', '-n', '-P', '-L', '-d', '-E', '-s', '-a', '-J', '-R', '-S'},
    'timeout': {'-s', '-k', '--signal', '--kill-after'},
    'nice': {'-n'},
    'ionice': {'-c', '-n', '-p'},
    'nohup': set(),
    'exec': {'-a'},
    'command': set(),
    'builtin': set(),
    'time': set(),
    'stdbuf': {'-i', '-o', '-e'},
    'setsid': set(),
    'watch': {'-n', '--interval'},
}


class Tok(str):
    """A word of the command. `bad` is true when its text is not literal for the shell: an unquoted $, backtick,
    substitution, brace or glob character, which the shell may expand into other words."""
    bad = False


def make_word(text, bad):
    tok = Tok(text)
    tok.bad = bad
    return tok


class Parser(object):
    def __init__(self, text):
        self.s = text
        self.n = len(text)
        self.i = 0
        self.segs = []
        self.pending = []

    def new_seg(self):
        seg = {'tok': [], 'doc': []}
        self.segs.append(seg)
        return seg

    def read_heredocs(self):
        for delim, strip, seg in self.pending:
            lines = []
            while self.i < self.n:
                j = self.s.find('\n', self.i)
                if j < 0:
                    line = self.s[self.i:]
                    self.i = self.n
                else:
                    line = self.s[self.i:j]
                    self.i = j + 1
                if (line.lstrip('\t') if strip else line) == delim:
                    break
                lines.append(line)
            seg['doc'].append('\n'.join(lines))
        self.pending = []

    def single_quoted(self):
        j = self.s.find("'", self.i)
        if j < 0:
            text, self.i = self.s[self.i:], self.n
        else:
            text, self.i = self.s[self.i:j], j + 1
        return text

    def double_quoted(self):
        buf = []
        s = self.s
        while self.i < self.n:
            c = s[self.i]
            if c == '\\' and self.i + 1 < self.n:
                buf.append(s[self.i + 1])
                self.i += 2
            elif c == '"':
                self.i += 1
                break
            elif c == '$' and s[self.i + 1:self.i + 2] == '(':
                self.i += 2
                self.code(')')
                buf.append('$()')
            elif c == '`':
                self.i += 1
                self.code('`')
                buf.append('``')
            else:
                buf.append(c)
                self.i += 1
        return ''.join(buf)

    def code(self, closer):
        s = self.s
        seg = self.new_seg()
        tok = []
        has = False
        bad = False

        def flush():
            if has:
                seg['tok'].append(make_word(''.join(tok), bad))

        while self.i < self.n:
            c = s[self.i]
            if closer == ')' and c == ')':
                flush()
                self.i += 1
                return
            if closer == '`' and c == '`':
                flush()
                self.i += 1
                return
            if c in ' \t\r':
                flush()
                tok, has, bad = [], False, False
                self.i += 1
            elif c == '\n':
                flush()
                tok, has, bad = [], False, False
                self.i += 1
                seg = self.new_seg()
                self.read_heredocs()
            elif c == '\\':
                if s[self.i + 1:self.i + 2] == '\n':
                    self.i += 2
                else:
                    tok.append(s[self.i + 1:self.i + 2])
                    has = True
                    self.i += 2
            elif c == "'":
                self.i += 1
                tok.append(self.single_quoted())
                has = True
            elif c == '"':
                self.i += 1
                tok.append(self.double_quoted())
                has = True
            elif c == '$' and s[self.i + 1:self.i + 2] == '(':
                self.i += 2
                self.code(')')
                tok.append('$()')
                has = True
                bad = True
            elif c == '`':
                self.i += 1
                self.code('`')
                tok.append('``')
                has = True
                bad = True
            elif c == '(':
                flush()
                tok, has, bad = [], False, False
                self.i += 1
                self.code(')')
                seg = self.new_seg()
            elif c == ')':
                flush()
                tok, has, bad = [], False, False
                self.i += 1
                seg = self.new_seg()
            elif c in ';&|':
                flush()
                tok, has, bad = [], False, False
                self.i += 1
                seg = self.new_seg()
            elif c == '#' and not has and (self.i == 0 or s[self.i - 1] in ' \t\n;&|()'):
                while self.i < self.n and s[self.i] != '\n':
                    self.i += 1
            elif c == '<' and s[self.i:self.i + 2] == '<<' and s[self.i:self.i + 3] != '<<<':
                j = self.i + 2
                strip = s[j:j + 1] == '-'
                if strip:
                    j += 1
                while j < self.n and s[j] in ' \t':
                    j += 1
                if j < self.n and s[j] in '\'"':
                    k = s.find(s[j], j + 1)
                    k = self.n if k < 0 else k
                    delim = s[j + 1:k]
                    j = k + 1
                else:
                    k = j
                    while k < self.n and s[k] not in ' \t\n;&|()<>':
                        k += 1
                    delim = s[j:k].replace('\\', '')
                    j = k
                self.pending.append((delim, strip, seg))
                self.i = j
            else:
                tok.append(c)
                has = True
                if c in '$*?[{}':
                    bad = True
                self.i += 1
        flush()


# What the researcher may run. A kubectl invocation is allowed when it passes judge(); everything else is
# refused with a reason. `kubectl` flags and subcommands that are not named here are refused.
RESEARCHER = 'deployment-k8s-researcher'
# global flags: with a value, and without
GLOBAL_VALUE = {'--context', '-n', '--namespace', '--request-timeout', '--kubeconfig', '-v', '--v'}
GLOBAL_BOOL = {'-A', '--all-namespaces'}
SHORT_VALUE = {'-n', '-o', '-l', '-L', '-v'}
DENIED_FLAGS = {
    '--as', '--as-group', '--as-uid', '--token', '--raw', '--server', '-s', '--user', '--cluster',
    '--username', '--password', '-f', '--filename', '-k', '--kustomize',
}
# subcommand -> (flags with a value, flags without); a flag that takes an optional value is written --flag=value
SUBCOMMANDS = {
    'get': ({'-o', '--output', '-l', '--selector', '--field-selector', '-L', '--label-columns', '--sort-by',
             '--chunk-size', '--template', '--subresource'},
            {'--show-labels', '--show-kind', '--no-headers', '--ignore-not-found', '--show-managed-fields'}),
    'describe': ({'-l', '--selector', '--chunk-size'}, {'--show-events'}),
    'explain': ({'--api-version', '-o', '--output'}, {'--recursive'}),
    'api-resources': ({'--api-group', '--verbs', '--categories', '-o', '--output', '--sort-by'},
                      {'--cached', '--namespaced', '--no-headers'}),
    'api-versions': (set(), set()),
    'version': ({'-o', '--output'}, {'--client'}),
    'top': ({'-l', '--selector', '--sort-by', '--field-selector'},
            {'--containers', '--no-headers', '--sum', '--use-protocol-buffers'}),
    'auth can-i': ({'--subresource'}, {'--list', '-q', '--quiet', '--no-headers'}),
    'config current-context': (set(), set()),
    'config get-contexts': ({'-o', '--output'}, {'--no-headers'}),
    'cluster-info': (set(), set()),
}
TWO_WORDS = {'auth', 'config'}
# subcommand -> how many positional arguments (kinds, names, contexts) it takes at most; None is any number
MAX_POSITIONAL = {
    'get': None, 'describe': None, 'explain': 1, 'api-resources': 0, 'api-versions': 0, 'version': 0, 'top': None,
    'auth can-i': 3, 'config current-context': 0, 'config get-contexts': 1, 'cluster-info': 0,
}
LITERAL = re.compile(r'^[A-Za-z0-9._:/,@+-]+$')


def is_secret(positional):
    for part in positional.split(','):
        if part.split('/', 1)[0].split('.', 1)[0].lower() in ('secret', 'secrets'):
            return True
    return False


def judge(args, dynamic):
    """None when this `kubectl` invocation is read-only by the allow-list, else the reason it is not."""
    if args is None:
        return 'the command is nested too deeply to be read'
    if dynamic:
        return 'its arguments are not known here (they come from xargs or find -exec)'
    toks = []
    i = 0
    while i < len(args):
        if REDIR.match(args[i]):
            if REDIR_ALONE.match(args[i]):
                i += 1
        else:
            toks.append(args[i])
        i += 1
    if any(getattr(x, 'bad', False) for x in toks):
        return 'an argument holds an unquoted $, backtick, glob or brace, so it cannot be read with confidence'
    sub = None
    need_second = False
    positional = []
    i = 0
    while i < len(toks):
        tok = toks[i]
        i += 1
        if tok == '--':
            return 'the argument terminator -- is not allowed'
        if tok.startswith('-') and tok != '-':
            name, eq, value = tok.partition('=')
            if not tok.startswith('--') and len(tok) > 2 and tok[:2] in SHORT_VALUE:
                name, eq, value = tok[:2], '=', tok[2:]
            if name in DENIED_FLAGS:
                return 'the flag %s is not allowed' % name
            values, bools = SUBCOMMANDS.get(sub, (set(), set()))
            if name in GLOBAL_VALUE or name in values:
                if not eq:
                    if i >= len(toks):
                        return 'the flag %s has no value' % name
                    i += 1
            elif name in GLOBAL_BOOL or name in bools:
                pass
            else:
                return 'the flag %s is not allowed (here)' % name
        elif sub is None or need_second:
            if sub is None:
                sub = tok
                if sub in TWO_WORDS:
                    need_second = True
                    continue
            else:
                sub = sub + ' ' + tok
                need_second = False
            if sub not in SUBCOMMANDS:
                return '`kubectl %s` is not on the allow-list' % sub
        else:
            positional.append(tok)
    if sub is None or need_second:
        return 'the subcommand is missing or not on the allow-list'
    limit = MAX_POSITIONAL[sub]
    if limit is not None and len(positional) > limit:
        return 'the argument %s is not allowed for `kubectl %s`' % (positional[limit], sub)
    for pos in positional:
        if not LITERAL.match(pos):
            return 'the argument %r is not a plain kind or name' % str(pos)
        if is_secret(pos):
            return 'the resource kind Secret is not allowed'
    return None


def scan(text, depth, out, dynamic=False):
    if not text:
        return
    if depth > MAX_DEPTH:
        if re.search(r'(^|[^A-Za-z0-9_-])(kubectl|helm)([^A-Za-z0-9_-]|$)', text):
            out.append({'prog': 'kubectl', 'args': None, 'dynamic': False})
        return
    parser = Parser(text)
    parser.code(None)
    for seg in parser.segs:
        check(seg['tok'], seg['doc'], depth, out, dynamic)


def check(tokens, docs, depth, out, dynamic=False):
    if depth > MAX_DEPTH:
        return
    t = list(tokens)
    while t:
        first = t[0]
        if ASSIGN.match(first) or first in SKIP_WORDS:
            t.pop(0)
        elif REDIR.match(first):
            t.pop(0)
            if REDIR_ALONE.match(first) and t:
                t.pop(0)
        else:
            break
    if not t:
        return
    base = t[0].rsplit('/', 1)[-1]
    if base.endswith('.exe'):
        base = base[:-4]
    if base in PROGRAMS:
        out.append({'prog': base, 'args': t[1:], 'dynamic': dynamic})
        return
    rest = t[1:]
    if base in WRAPPERS:
        if base == 'command' and ('-v' in rest or '-V' in rest):
            return
        takes_argument = WRAPPERS[base]
        while rest and rest[0].startswith('-') and rest[0] != '-':
            option = rest.pop(0)
            if option == '--':
                break
            if option in takes_argument and rest:
                rest.pop(0)
        if base == 'timeout' and rest:
            rest.pop(0)
        if base == 'watch' and rest:
            # watch takes the command as one string or as words; read it as text
            scan(' '.join(rest), depth + 1, out, dynamic)
        else:
            check(rest, docs, depth + 1, out, dynamic or base == 'xargs')
        return
    if base in SHELLS:
        has_script = False
        for idx, arg in enumerate(rest):
            if arg.startswith('-') and not arg.startswith('--') and 'c' in arg[1:] and idx + 1 < len(rest):
                scan(rest[idx + 1], depth + 1, out, dynamic)
                has_script = True
                break
        if not has_script:
            # a script from a file or from stdin: only the researcher's judgement looks at this
            out.append({'prog': 'shell', 'args': None, 'dynamic': False})
        for doc in docs:
            scan(doc, depth + 1, out, dynamic)
        return
    if base == 'eval':
        scan(' '.join(rest), depth + 1, out, dynamic)
        return
    if base == 'find':
        for idx, arg in enumerate(rest):
            if arg in ('-exec', '-execdir', '-ok', '-okdir'):
                check(rest[idx + 1:], [], depth + 1, out, True)


try:
    data = json.load(sys.stdin)
    if data.get('tool_name') == 'Bash' and data.get('agent_id'):
        found = []  # the invocations of kubectl and helm, and of shells whose script is not in the command
        scan((data.get('tool_input') or {}).get('command') or '', 0, found)
        if found:
            if data.get('agent_type') == RESEARCHER:
                # judged one by one: helm first, then each kubectl invocation
                for item in found:
                    if item['prog'] == 'helm':
                        print('helm')
                        print('`helm` is not allowed')
                        break
                else:
                    for item in found:
                        if item['prog'] == 'shell':
                            reason = 'a shell that reads its script from a file or from stdin cannot be read here (use bash -c)'
                        else:
                            reason = judge(item['args'], item['dynamic'])
                        if reason:
                            print('kubectl')
                            print(reason)
                            break
            else:
                for item in found:
                    if item['prog'] in PROGRAMS:
                        print(item['prog'])
                        break
except Exception:
    sys.exit(3)
PYEOF

# The program that would run, one word, or nothing; for the researcher agent a second line says why.
out=''
status=1
if command -v python3 > /dev/null 2>&1; then
    out=$(printf '%s' "$input" | python3 -I -c "$PY" 2> /dev/null)
    status=$?
fi
blocked=$(printf '%s\n' "$out" | sed -n 1p)
reason=$(printf '%s\n' "$out" | sed -n 2p)

if [ "$status" -ne 0 ]; then
    # No python3, or it failed: a text match of the raw JSON. Only a subagent (non-empty agent_id) is looked at,
    # and only a program at the start of the command or after ; & | ( ` or a newline, optionally behind
    # variable assignments and wrappers (sudo, env, xargs, ...), optionally with a path. It also matches such
    # text inside quotes (it errs toward blocking there) and does not see into `bash -c`. The exception for the
    # researcher agent does not apply here: its allow-list needs the parser.
    blocked=''
    reason='the command could not be checked against the allow-list (no python3, or the check failed)'
    if printf '%s' "$input" | grep -Eq '"agent_id"[[:space:]]*:[[:space:]]*"[^"]'; then
        start='("command"[[:space:]]*:[[:space:]]*"|[;&|(`]|\\n)[[:space:]]*'
        prefix='(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|if|then|else|do|while|until|!|sudo|doas|env|exec|command|time|nohup|xargs|timeout|nice|watch|[0-9]+[smhd]?)[[:space:]]+(-[^[:space:]]+[[:space:]]+([^[:space:];&|()\\"-][^[:space:];&|()\\"]*[[:space:]]+)?)*)*'
        program='([^[:space:];&|()"]*/)?(kubectl|helm)([[:space:]\\"]|$)'
        match=$(printf '%s' "$input" | grep -Eo "${start}${prefix}${program}" 2> /dev/null | head -n 1)
        if [ -n "$match" ]; then
            case $match in
                *helm*) blocked=helm ;;
                *) blocked=kubectl ;;
            esac
        fi
    fi
fi

if [ -n "$blocked" ]; then
    if printf '%s' "$input" | grep -Eq '"agent_type"[[:space:]]*:[[:space:]]*"deployment-k8s-researcher"' && [ -n "$reason" ]; then
        researcher_message "$reason"
    else
        message "$blocked"
    fi
    exit 2
fi
exit 0
