#!/usr/bin/env bash
# Checks the mechanical rules of a pull request described in ../SKILL.md on the current branch and changes nothing:
# it does not fetch, commit, push or open anything.
#
#   .claude/skills/deployment-pull-request/scripts/check-pr.sh [--base <ref>] [--pr <number>] [--title "<title>"]
#                                                              [<description file>]
#
# The branch is compared with its merge base with <ref> (default origin/main, as last fetched). Every problem is
# printed as <where>: <problem> and the exit status is 1 when there is any. Lines starting with "note:" need a look
# and do not fail the check. Whether the text is true, short and public is not checked.

set -u

BASE_REF="origin/main"
PR=""
TITLE=""
TITLE_SET=0
DESCRIPTION=""

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
    case "$1" in
        --base|--pr|--title)
            if [ $# -lt 2 ]; then echo "$1 needs a value" >&2; exit 2; fi
            case "$1" in
                --base) BASE_REF="$2" ;;
                --pr) PR="$2" ;;
                --title) TITLE="$2"; TITLE_SET=1 ;;
            esac
            shift 2
            ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "unknown option $1" >&2; usage >&2; exit 2 ;;
        *) DESCRIPTION="$1"; shift ;;
    esac
done

case "${PR}" in
    ''|*[!0-9]*) [ -z "${PR}" ] || { echo "--pr needs a number" >&2; exit 2; } ;;
esac

if [ -n "${DESCRIPTION}" ]; then
    case "${DESCRIPTION}" in
        /*) ;;
        *) DESCRIPTION="$(pwd)/${DESCRIPTION}" ;;
    esac
fi

ROOT="$(git rev-parse --show-toplevel 2> /dev/null)" || { echo "not inside a git repository" >&2; exit 2; }
cd "${ROOT}" || exit 2

PROBLEMS=0
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

problem() {
    echo "$1"
    PROBLEMS=$((PROBLEMS + 1))
}
note() { echo "note: $1"; }

# subject_problems <subject>: prints what breaks the style of a title or a commit subject, one per line
subject_problems() {
    S="$1"
    case "${S}" in
        'fixup! '*) return 0 ;;
    esac
    [ -n "${S}" ] || { echo "is empty"; return 0; }
    case "${S}" in
        *.) echo "ends with a full stop" ;;
    esac
    case "${S}" in
        'squash! '*|'amend! '*|[Ww][Ii][Pp]|[Ww][Ii][Pp][\ :]*) echo "is a squash!, amend! or WIP commit" ;;
    esac
    if echo "${S}" | grep -Eq '^[a-z]+(\([^)]*\))?!?: '; then
        echo "has a conventional-commit prefix"
    fi
    if echo "${S}" | grep -Eq '^\[?[A-Z][A-Z0-9]+-[0-9]+\]?'; then
        echo "has a ticket prefix"
    fi
    if echo "${S}" | grep -Eq ' \(#[0-9]+\)$'; then
        echo "ends with a pull request number, GitHub appends it"
    fi
    FIRST="${S%% *}"
    case "${FIRST}" in
        [A-Z]*)
            # an acronym, a variable or a file name keeps its case
            if ! echo "${FIRST}" | grep -Eq '^[A-Z0-9_]+$|[./]'; then
                echo "starts with a capital letter"
            fi
            ;;
    esac
    case "${FIRST}" in
        added|adds|updated|updates|removed|removes|changed|changes|fixed|fixes|implemented|improved|refactored|created|moved)
            echo "is not in the imperative (${FIRST})" ;;
    esac
    case "${S}" in
        *'`'*) echo "contains backticks" ;;
    esac
    return 0
}

# Branch

BRANCH="$(git symbolic-ref --quiet --short HEAD 2> /dev/null)" || BRANCH=""
if [ -z "${BRANCH}" ]; then
    problem "branch: HEAD is detached, the work belongs on a branch"
elif [ "${BRANCH}" = "main" ] || [ "${BRANCH}" = "master" ]; then
    problem "branch: on ${BRANCH}, the work belongs on a branch of its own"
elif ! echo "${BRANCH}" | grep -Eq '^[a-z]{2,3}-[a-z0-9]+(-[a-z0-9.]+)*$'; then
    note "branch: ${BRANCH} does not follow <initials>-<topic>"
fi

if ! git rev-parse --verify --quiet "${BASE_REF}^{commit}" > /dev/null; then
    echo "${BASE_REF} does not exist, give another one by --base" >&2
    exit 2
fi
BASE="$(git merge-base HEAD "${BASE_REF}")" || { echo "no merge base with ${BASE_REF}" >&2; exit 2; }
BEHIND="$(git rev-list --count "HEAD..${BASE_REF}")"
[ "${BEHIND}" -gt 0 ] && note "branch: ${BASE_REF} has ${BEHIND} commits the branch does not have (as last fetched)"

# Commits

git log --reverse --format='%H %P' "${BASE}..HEAD" > "${WORK}/commits"
if [ ! -s "${WORK}/commits" ]; then
    problem "commits: the branch has no commits over ${BASE_REF}"
fi
FIXUPS=0
while read -r HASH PARENTS; do
    SHORT="$(git rev-parse --short "${HASH}")"
    SUBJECT="$(git log -1 --format=%s "${HASH}")"
    case "${PARENTS}" in
        *' '*) problem "commit ${SHORT} \"${SUBJECT}\": is a merge commit, the branch has a linear history" ;;
    esac
    case "${SUBJECT}" in
        'fixup! '*) FIXUPS=$((FIXUPS + 1)) ;;
    esac
    subject_problems "${SUBJECT}" > "${WORK}/subject"
    while IFS= read -r WHAT; do
        problem "commit ${SHORT} \"${SUBJECT}\": subject ${WHAT}"
    done < "${WORK}/subject"
    if git log -1 --format=%B "${HASH}" | grep -Eiq '^(co-authored-by|claude-session):|generated with \[?claude|claude\.ai/code|noreply@anthropic\.com'; then
        problem "commit ${SHORT} \"${SUBJECT}\": message has an attribution (Co-Authored-By, Claude-Session or a Claude Code footer)"
    fi
done < "${WORK}/commits"
if [ "${FIXUPS}" -eq 1 ]; then
    note "commits: 1 fixup commit to fold before the merge"
elif [ "${FIXUPS}" -gt 1 ]; then
    note "commits: ${FIXUPS} fixup commits to fold before the merge"
fi

if [ "${TITLE_SET}" = 1 ]; then
    subject_problems "${TITLE}" > "${WORK}/subject"
    while IFS= read -r WHAT; do
        problem "title \"${TITLE}\": ${WHAT}"
    done < "${WORK}/subject"
    case "${TITLE}" in
        'fixup! '*) problem "title \"${TITLE}\": is a fixup subject" ;;
    esac
    if [ "${#TITLE}" -gt 60 ]; then
        problem "title \"${TITLE}\": has ${#TITLE} characters, at most 60 (name the main change, the rest belongs to the description)"
    fi
fi

# Changed files

git diff --name-only "${BASE}" HEAD > "${WORK}/changed"
git diff --check "${BASE}" HEAD > "${WORK}/check" 2>&1
grep -E '^[^+ ].*:[0-9]+: ' "${WORK}/check" | while IFS= read -r LINE; do echo "${LINE}"; done > "${WORK}/check-problems"
while IFS= read -r LINE; do problem "${LINE}"; done < "${WORK}/check-problems"

if [ -s "${WORK}/changed" ]; then
    SUMMARY="$(awk -F/ '{ top = (NF > 1) ? $1 "/" : $1; count[top]++ } END { for (t in count) print t " " count[t] }' "${WORK}/changed" | LC_ALL=C sort | tr '\n' ',' | sed 's/,$//; s/,/, /g')"
    note "files: the branch changes $(wc -l < "${WORK}/changed" | tr -d ' ') files (${SUMMARY})"
fi
EXPECTED="$(grep -c '^tests/scenarios/[^/]*/expected/' "${WORK}/changed")"
[ "${EXPECTED}" -gt 0 ] && note "tests: ${EXPECTED} expected files changed, read their diff: git diff ${BASE_REF}...HEAD -- tests/scenarios"
if grep -q '^deploy/' "${WORK}/changed" && ! grep -Eq '^(docs/|README\.md$)' "${WORK}/changed"; then
    note "docs: deploy/ changed and no page did, check it by the deployment-docs skill"
fi

git status --porcelain --untracked-files=all > "${WORK}/status"
if [ -s "${WORK}/status" ]; then
    note "files: $(wc -l < "${WORK}/status" | tr -d ' ') files have uncommitted changes, they are not part of the pull request"
fi

# Documentation

CHECK_DOCS=".claude/skills/deployment-docs/scripts/check-docs.sh"
if [ -f "${CHECK_DOCS}" ]; then
    bash "${CHECK_DOCS}" > "${WORK}/docs" 2>&1
    OTHER=0
    while IFS= read -r LINE; do
        [ "${LINE}" = "No problems found" ] && continue
        FILE="${LINE%%:*}"
        if grep -Fxq -- "${FILE}" "${WORK}/changed"; then
            problem "${LINE}"
        else
            OTHER=$((OTHER + 1))
        fi
    done < "${WORK}/docs"
    [ "${OTHER}" -gt 0 ] && note "docs: check-docs.sh prints ${OTHER} problems in files the branch does not change"
fi

# Upgrade notes: the top-level bullets the branch adds or changes in UPGRADE.md

git diff -U0 "${BASE}" HEAD -- UPGRADE.md | awk '
    /^@@/ {
        match($0, /\+[0-9]+/)
        line = substr($0, RSTART + 1, RLENGTH - 1) - 1
        next
    }
    /^\+\+\+/ { next }
    /^\+/ {
        line++
        text = substr($0, 2)
        if (text !~ /^- /) next
        if (match(text, /\(\[#[0-9]+\]\(https:\/\/github\.com\/shopsys\/deployment\/pull\/[0-9]+\)\)$/)) {
            link = substr(text, RSTART, RLENGTH)
            shown = link; sub(/^\(\[#/, "", shown); sub(/\].*$/, "", shown)
            target = link; sub(/^.*\/pull\//, "", target); sub(/\)\)$/, "", target)
            print line " " (shown == target ? shown : "mismatch")
        } else {
            print line " none"
        }
    }
' > "${WORK}/notes"
# the pull requests the notes linked before the branch: a note linking one of them is an older note the branch edits
git show "${BASE}:UPGRADE.md" 2> /dev/null | grep -Eo 'shopsys/deployment/pull/[0-9]+' | sed 's/.*\///' | LC_ALL=C sort -u > "${WORK}/old-links"
while read -r LINE LINK; do
    case "${LINK}" in
        none)
            if [ -n "${PR}" ]; then
                problem "UPGRADE.md:${LINE}: the note does not end with ([#${PR}](https://github.com/shopsys/deployment/pull/${PR}))"
            else
                note "UPGRADE.md:${LINE}: link missing until the PR exists"
            fi
            ;;
        mismatch) problem "UPGRADE.md:${LINE}: the number and the URL of the link differ" ;;
        *)
            if [ -n "${PR}" ] && [ "${LINK}" != "${PR}" ] && ! grep -Fxq -- "${LINK}" "${WORK}/old-links"; then
                problem "UPGRADE.md:${LINE}: the note links #${LINK}, its pull request is #${PR}"
            fi
            ;;
    esac
done < "${WORK}/notes"

# Upgrade notes the branch adds: a top-level bullet of UPGRADE.md whose first line, without its links, is not in
# UPGRADE.md of the base (a repaired or renamed link of an old note does not make it an added note)

git show "${BASE}:UPGRADE.md" 2> /dev/null | awk '/^- / { s = $0; gsub(/\[[^]]*\]\([^)]*\)/, "[]", s); print s }' > "${WORK}/old-bullets"
git show "HEAD:UPGRADE.md" 2> /dev/null | awk -v old="${WORK}/old-bullets" '
    function report(no, text) { print "UPGRADE.md:" no ": " text }
    function check(   i, line, no, fence, diff, count, lang, text, low, w, k) {
        if (!isnew) return
        fence = 0; diff = 0; count = 0
        for (i = 1; i <= n; i++) {
            line = L[i]; no = first + i - 1
            if (index(line, "\342\200\224") || index(line, "\342\200\223")) report(no, "a long dash")
            if (line ~ /^ *```/) {
                if (!fence) {
                    fence = 1
                    lang = line; sub(/^ *```/, "", lang)
                    if (lang == "") report(no, "a code block without a language")
                    diff = (lang == "diff")
                    if (!diff) count++
                } else {
                    if (!diff) count++
                    fence = 0; diff = 0
                }
                continue
            }
            if (fence) { if (!diff && line !~ /^[ \t]*$/) count++; continue }
            if (line ~ /^[ \t]*$/) continue
            count++
            if (line ~ /^   +[-*] /) report(no, "a third nesting level")
            text = line
            sub(/^ *- /, "", text)
            gsub(/`[^`]*`/, "", text)
            gsub(/\]\([^)]*\)/, "]", text)
            if (index(text, " - ")) report(no, "a dash")
            low = " " tolower(text) " "
            gsub(/[^a-z0-9_]/, " ", low)
            gsub(/ +/, " ", low)
            for (k = 1; k <= nwords; k++) {
                w = words[k]
                if (index(low, " " w " ")) report(no, "the word \"" w "\" is banned in a note")
            }
        }
        if (count > 4) report(first, "the note has " count " lines outside diff blocks, the limit is 4")
    }
    BEGIN {
        while ((getline l < old) > 0) known[l] = 1
        # the filler words of deployment-docs and the history words of deployment-upgrade-notes
        nwords = split("simply|just|easily|seamlessly|powerful|please|note that|now|new|no longer", words, "|")
    }
    /^- / || /^#/ {
        check()
        n = 0; isnew = 0
        if ($0 ~ /^- /) {
            s = $0; gsub(/\[[^]]*\]\([^)]*\)/, "[]", s)
            isnew = !(s in known)
            first = NR; n = 1; L[1] = $0
        }
        next
    }
    n > 0 { n++; L[n] = $0 }
    END { check() }
' > "${WORK}/note-problems"
while IFS= read -r LINE; do problem "${LINE}"; done < "${WORK}/note-problems"

# Description

if [ -n "${DESCRIPTION}" ]; then
    D="${DESCRIPTION}"
    if [ ! -f "${D}" ]; then
        problem "${D}: does not exist"
    else
        awk -v file="${D}" '
            { L[NR] = $0 }
            /^[ ]*(```|~~~)/ { F[NR] = 1; fence = !fence; next }
            { F[NR] = fence }
            function blank(i) { return L[i] ~ /^[ \t]*$/ }
            function problem(i, text) { print "P " file ":" i ": " text }
            END {
                for (i = 1; i <= NR; i++) if (!F[i] && L[i] == "---") { rule = i; break }
                if (!rule) { print "P " file ": no horizontal rule (---) between the part for the reviewer and the details"; rule = NR + 1 }
                top = 0
                for (i = 1; i < rule; i++) {
                    if (!blank(i) && L[i] !~ /^<!--/) top++
                    if (!F[i] && L[i] ~ /<details>/) problem(i, "the <details> block belongs below the rule")
                }
                if (top > 25) print "N " file ": the part above the rule has " top " lines, keep it to about 10 to 20"
                opened = 0; closed = 0; count = 0
                for (i = rule + 1; i <= NR; i++) {
                    if (F[i]) { if (!opened || closed) problem(i, "text below the rule outside the <details> block"); continue }
                    if (L[i] ~ /<details>/) {
                        count++
                        if (L[i] !~ /^<details>[ \t]*$/) problem(i, "<details> has to stand alone at the start of the line")
                        if (count == 1) opened = i
                        continue
                    }
                    if (L[i] ~ /^<\/details>/) {
                        if (!closed) closed = i
                        if (!blank(i - 1)) problem(i, "no blank line before </details>")
                        continue
                    }
                    if (!blank(i) && (!opened || closed)) problem(i, "text below the rule outside the <details> block")
                }
                if (rule <= NR) {
                    if (count == 0) print "P " file ": no <details> block below the rule"
                    if (count > 1) print "P " file ": more than one <details> block below the rule"
                    if (opened && !closed) print "P " file ": the <details> block is not closed"
                }
                if (opened) {
                    s = opened + 1
                    if (L[s] != "<summary>Details for AI-assisted review</summary>")
                        problem(s, "the line after <details> is not <summary>Details for AI-assisted review</summary>")
                    else if (!blank(s + 1))
                        problem(s + 1, "no blank line after </summary>")
                }
            }
        ' "${D}" > "${WORK}/description"
        while IFS= read -r LINE; do
            case "${LINE}" in
                'P '*) problem "${LINE#P }" ;;
                'N '*) note "${LINE#N }" ;;
            esac
        done < "${WORK}/description"

        grep -n '<!--' "${D}" | while IFS=: read -r N _; do echo "${D}:${N}: a comment of the template is left"; done > "${WORK}/d1"
        grep -n '<[A-Z][a-z]' "${D}" | while IFS=: read -r N _; do echo "${D}:${N}: a placeholder of the template is left"; done >> "${WORK}/d1"
        grep -Ein 'co-authored-by|claude-session|generated with \[?claude|claude\.ai/code' "${D}" | while IFS=: read -r N _; do echo "${D}:${N}: an attribution"; done >> "${WORK}/d1"
        grep -n -e $'\xe2\x80\x94' -e $'\xe2\x80\x93' "${D}" | while IFS=: read -r N _; do echo "${D}:${N}: an em or en dash"; done >> "${WORK}/d1"
        grep -En 'https?://[^/[:space:]@]+:[^/[:space:]@]+@' "${D}" | while IFS=: read -r N _; do echo "${D}:${N}: a URL with credentials"; done >> "${WORK}/d1"
        # commit hashes: hexadecimal words of 7 to 40 characters with a digit and a letter, or naming a commit here
        LC_ALL=C tr -c '[:alnum:]' '\n' < "${D}" | grep -E '^[0-9a-f]{7,40}$' | LC_ALL=C sort -u | while IFS= read -r WORD; do
            if { echo "${WORD}" | grep -q '[0-9]' && echo "${WORD}" | grep -q '[a-f]'; } \
                || git rev-parse --verify --quiet "${WORD}^{commit}" > /dev/null 2>&1; then
                grep -n -w -- "${WORD}" "${D}" | while IFS=: read -r N _; do echo "${D}:${N}: a commit hash (${WORD})"; done
            fi
        done >> "${WORK}/d1"
        while IFS= read -r LINE; do problem "${LINE}"; done < "${WORK}/d1"

        grep -En '(^|[^[:alnum:]`/])@[A-Za-z0-9][A-Za-z0-9-]*' "${D}" | while IFS=: read -r N _; do
            note "${D}:${N}: an @mention notifies that login"
        done
    fi
fi

if [ "${PROBLEMS}" -gt 0 ]; then
    echo "${PROBLEMS} problems"
    exit 1
fi
exit 0
