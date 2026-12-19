#!/usr/bin/env bash
# Checks the mechanical rules of the documentation described in ../SKILL.md and changes nothing.
#
#   .claude/skills/deployment-docs/scripts/check-docs.sh [<repository root>]
#
# README.md and the pages in docs/getting-started, docs/guides and docs/reference get every check (only files that git
# tracks or would track, so ignored files are skipped), UPGRADE.md only the check of its links (a note of an old version
# may link the state of that version, so links into shopsys/shopsys and project-base are not checked there), deploy/ the
# references of its messages (full URL of an existing page) and comments (path of an existing page) to the documentation. Other directories of docs/ are reported when git tracks files in them.
# Every problem is printed as <file>:<line>: <problem>, the exit status is 1 when there is any. The rules that need
# judgement (truth, wording, what goes where) are not checked.

set -u

ROOT="${1:-.}"
cd "${ROOT}" || exit 2

SEP=$'\x1f'
PROBLEMS=0
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

IN_GIT=0
git rev-parse --is-inside-work-tree > /dev/null 2>&1 && IN_GIT=1

# docs_pages: the pages of the three groups, the files git tracks or would track
docs_pages() {
    if [ "${IN_GIT}" = 1 ]; then
        git ls-files --cached --others --exclude-standard -- docs/getting-started docs/guides docs/reference 2> /dev/null
    else
        find docs/getting-started docs/guides docs/reference -type f 2> /dev/null
    fi | grep '\.md$' | while IFS= read -r PAGE; do [ -f "${PAGE}" ] && echo "${PAGE}"; done | LC_ALL=C sort -u
}

# docs_elsewhere: Markdown files of other directories of docs/, only those git tracks
docs_elsewhere() {
    [ "${IN_GIT}" = 1 ] || return 0
    git ls-files -- docs 2> /dev/null | grep '\.md$' | grep -v -e '^docs/getting-started/' -e '^docs/guides/' -e '^docs/reference/' | LC_ALL=C sort -u
}

# section_of <file> <title>: the lines of the ## section with that title
section_of() {
    awk -v heading="## $2" '$0 == heading { found = 1; next } /^## / { found = 0 } found' "$1"
}

# has_line <file> <exact line> and has_prefix <file> <prefix>
has_line() { grep -Fxq -- "$2" "$1"; }
has_prefix() { PREFIX="$2" awk 'index($0, ENVIRON["PREFIX"]) == 1 { found = 1 } END { exit !found }' "$1"; }

problem() {
    echo "$1"
    PROBLEMS=$((PROBLEMS + 1))
}

# anchors_of <markdown file>: the anchors GitHub gives to its headings, one per line
anchors_of() {
    awk '
        /^[ ]*(```|~~~)/ { fence = !fence; next }
        fence { next }
        /^#{1,6} / {
            text = $0
            sub(/^#+ +/, "", text)
            gsub(/`/, "", text)
            slug = tolower(text)
            gsub(/[^a-z0-9 _-]/, "", slug)
            gsub(/ /, "-", slug)
            if (slug in seen) { seen[slug]++; print slug "-" seen[slug] } else { seen[slug] = 0; print slug }
        }
    ' "$1"
}

# scan <file> <mode: all|links> <group: Getting started|Guides|Reference|none>
# Prints the problems it finds itself, and LINK and LOG records for the checks that need the file system.
scan() {
    LC_ALL=C awk -v file="$1" -v mode="$2" -v group="$3" -v SEP="${SEP}" '
        function err(msg) { print file ":" NR ": " msg }
        function strip_code(s) { gsub(/`[^`]*`/, "", s); return s }
        function cells(row, arr,   t) { t = row; sub(/^\| /, "", t); sub(/ \|[ ]*$/, "", t); return split(t, arr, / \| /) }
        BEGIN {
            fence = 0; comment = 0; callouts = 0; h2count = 0; glance = 0; table_header = ""; tkind = ""
            yaml_item = "^[ ]*-[ ]+[A-Za-z0-9_.\"\047/-]+:([ ]|$)"
            stage_order["Preparation"] = 1; stage_order["Validation"] = 2; stage_order["Cluster check"] = 3
            stage_order["Deployment"] = 4; stage_order["End"] = 5
            if (group == "Getting started") breadcrumb = "[Documentation](../../README.md#documentation) / [Getting started](../../README.md#getting-started)"
            if (group == "Guides") breadcrumb = "[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)"
            if (group == "Reference") breadcrumb = "[Documentation](../../README.md#documentation) / [Reference](../../README.md#reference)"
        }
        {
            line = $0

            # Code blocks: the language, and the lines of a log example for the check against its source
            if (fence) {
                if (match(line, /^[ ]*`+[ ]*$/)) {
                    ticks = line; gsub(/[^`]/, "", ticks)
                    if (length(ticks) >= fence_ticks) { fence = 0; source = ""; prev = line; next }
                }
                if (mode == "all" && source != "") {
                    content = line
                    for (i = 0; i < fence_indent && substr(content, 1, 1) == " "; i++) content = substr(content, 2)
                    if (content != "..." && content !~ /^[ ]+\.\.\.$/) print "LOG" SEP NR SEP source SEP content
                    if (content ~ /^===/ || content ~ /simulated/) err("log line of the test simulation, leave it out with ...")
                }
                if (mode == "all" && lang == "yaml") {
                    is_mapping = (line ~ yaml_item)
                    if (is_mapping && line !~ /^[ ]*-   [^ ]/) err("YAML list item that is a mapping has to be written -   key:")
                    if (!is_mapping && line ~ /^[ ]*-   [^ ]/) err("YAML list item that is a scalar has to be written - value")
                }
                prev = line
                next
            }
            if (match(line, /^[ ]*```+/)) {
                fence = 1
                ticks = substr(line, RSTART, RLENGTH); gsub(/[^`]/, "", ticks); fence_ticks = length(ticks)
                lang = substr(line, RSTART + RLENGTH); gsub(/^[ ]+|[ ]+$/, "", lang)
                fence_indent = match(line, /[^ ]/) - 1
                if (mode == "all" && lang == "") err("code block without a language")
                source = ""
                if (mode == "all" && match(last_nonblank, /^[ ]*<!-- tests\/scenarios\/[^ ]+ -->$/)) {
                    source = last_nonblank; sub(/^[ ]*<!-- /, "", source); sub(/ -->$/, "", source)
                }
                prev = line; last_nonblank = line
                next
            }

            # HTML comments
            if (comment) { if (index(line, "-->")) comment = 0; prev = line; next }
            if (index(line, "<!--") && !index(line, "-->")) { comment = 1; prev = line; next }

            # Links, checked by the caller
            text = strip_code(line)
            rest = text
            while (match(rest, /\]\([^)]+\)/)) {
                target = substr(rest, RSTART + 2, RLENGTH - 3)
                print "LINK" SEP NR SEP target
                label_end = RSTART
                label = substr(rest, 1, label_end - 1); sub(/.*\[/, "", label)
                if (mode == "all" && tolower(label) ~ /^(here|this|this page|link)$/) err("link text \"" label "\" does not name the target")
                rest = substr(rest, RSTART + RLENGTH)
            }
            if (mode != "all") { prev = line; next }

            if (NR == 1 && breadcrumb != "" && line != breadcrumb) err("the first line has to be the breadcrumb " breadcrumb)

            # Single line HTML comments are not prose
            if (line ~ /^[ ]*<!--.*-->[ ]*$/) { prev = line; if (line != "") last_nonblank = line; next }

            # Dashes and emphasis
            if (index(line, "\342\200\224") || index(line, "\342\200\223")) err("em or en dash")
            prose = text
            gsub(/\]\([^)]*\)/, "]", prose)
            sub(/^[ ]*([-*+]|[0-9]+\.)[ ]+/, "", prose)
            if (prose ~ / - /) err("\" - \" used as a dash")
            if (prose ~ /(^|[^*])\*[^* ][^*]*\*($|[^*])/ || prose ~ /(^|[ (])_[^_ ][^_]*_($|[ ).,:;])/) err("italics")
            if (prose ~ /(^|[ (<])https?:\/\//) err("bare URL, write a link with a text")

            # Headings
            is_heading = (line ~ /^#+ /)
            if (is_heading) {
                if (line ~ /^#### /) err("heading deeper than ###")
                if (index(line, "`")) err("code in a heading")
                if (line ~ /[.:!?]$/) err("heading ends with punctuation")
                if (line ~ /^#+ [0-9]+[.)]/) err("numbered heading")
                if (last_is_heading) err("heading directly after a heading")
                if (line ~ /^## /) { h2[++h2count] = substr(line, 4); if (group == "Reference") print "H2" SEP NR SEP substr(line, 4) }
            }
            if (line != "") last_is_heading = is_heading

            # Collapsed blocks
            if (index(line, "<details") && line != "<details>") err("<details> has to stand alone at the start of the line")
            if (index(line, "</details>") && line != "</details>") err("</details> has to stand alone at the start of the line")
            if (line == "</details>" && prev != "") err("blank line needed before </details>")
            if (prev ~ /<\/summary>[ ]*$/ && line != "") err("blank line needed after </summary>")
            if (match(line, /<summary>.*<\/summary>/)) {
                summary = line; sub(/.*<summary>/, "", summary); sub(/<\/summary>.*/, "", summary)
                if (line !~ /^<summary>/) err("<summary> has to start the line")
                if (summary ~ /^(Details|More|Advanced|Show more)$/) err("summary \"" summary "\" does not say what is inside")
            }

            # Callouts
            if (line ~ /^[ ]*> \[!/) {
                if (line !~ /^> \[!(NOTE|WARNING)\]$/) err("callout other than > [!NOTE] or > [!WARNING], or not at the start of the line")
                if (last_nonblank ~ /^[ ]*>/) err("callout next to another quote or callout")
                callouts++
            }

            # Tables
            is_separator = (line ~ /^\|[ ]*:?-+/ && prev ~ /^\|/)
            if (!is_separator && tkind != "") {
                if (line !~ /^\|/) tkind = ""
                else {
                    n = cells(line, c)
                    if (tkind == "Variable") {
                        if (n != 4) err("variables table row needs four cells")
                        else {
                            if (c[3] != "CI/CD variable" && c[3] != "`deploy-project.sh`" && c[3] != "Either" && c[3] != "`.gitlab-ci.yml`" && c[3] != "Predefined by GitLab") err("Set in has to be CI/CD variable, `deploy-project.sh`, Either, `.gitlab-ci.yml` or Predefined by GitLab, not " c[3])
                            key = c[1]; gsub(/`/, "", key); key = tolower(key)
                            if (tprev != "" && key < tprev) err("variables are not sorted alphabetically by name: " c[1])
                            tprev = key
                            if (group != "Reference") print "ROW" SEP NR SEP "Variable" SEP line
                        }
                    } else if (tkind == "Check") {
                        if (n != 4) err("checks table row needs four cells")
                        else {
                            if (!(c[2] in stage_order)) err("Stage has to be Preparation, Validation, Cluster check, Deployment or End, not " c[2])
                            else {
                                key = c[1]; gsub(/`/, "", key); key = tolower(key)
                                if (stage_order[c[2]] < tstage || (stage_order[c[2]] == tstage && key < tprev)) err("checks have to be in the order of the deployment (Stage, then the first cell alphabetically): " c[1])
                                tstage = stage_order[c[2]]; tprev = key
                            }
                            if (c[4] ~ /\[(ERROR|WARNING|SKIP|FAILED|OK)\]/) err("message in the log has to be without the status tag in square brackets")
                            if (index(c[4], "https://github.com/shopsys/deployment/blob/")) err("message in the log has to be without the trailing reference, see <URL>")
                            if (group != "Reference") print "ROW" SEP NR SEP "Check" SEP line
                        }
                    } else if (tkind == "Resource") {
                        if (n != 3) err("resources table row needs three cells")
                        else if (group != "Reference") print "ROW" SEP NR SEP "Resource" SEP line
                    }
                }
            }
            if (is_separator) {
                if (line !~ /^\|( --- \|)+$/) err("table separator has to be | --- | without alignment")
                header = prev
                first = header; sub(/^\|[ ]*/, "", first); sub(/[ ]*\|.*/, "", first)
                tkind = ""; tprev = ""; tstage = 0
                if (first == "Variable" && header == "| Variable | Default | Set in | Description |") tkind = "Variable"
                if (first == "Check" && header == "| Check | Stage | Result | Message in the log |") tkind = "Check"
                if (first == "Resource" && header == "| Resource | Left behind when | What the deployment does |") tkind = "Resource"
                if (first == "Part" && header != "| Part | Required | Must be sourced | What it prepares |") err("parts table needs the columns | Part | Required | Must be sourced | What it prepares |")
                if (first == "Variable" && header != "| Variable | Default | Set in | Description |") err("variables table needs the columns | Variable | Default | Set in | Description |")
                if (first == "Key" && header != "| Key | Default | Description |") err("keys table needs the columns | Key | Default | Description |")
                if (first == "Check" && header != "| Check | Stage | Result | Message in the log |") err("checks table needs the columns | Check | Stage | Result | Message in the log |")
                if (first == "Resource" && header != "| Resource | Left behind when | What the deployment does |") err("resources table needs the columns | Resource | Left behind when | What the deployment does |")
                if (header == "| At a glance | |") { glance = 1; glance_rows = "" }
            } else if (glance) {
                if (line ~ /^\|/) {
                    label = line; sub(/^\|[ ]*/, "", label); sub(/[ ]*\|.*/, "", label)
                    glance_rows = glance_rows (glance_rows == "" ? "" : ",") label
                    value = line; sub(/^\|[^|]*\|[ ]*/, "", value); sub(/[ ]*\|[ ]*$/, "", value)
                    if (label == "**You set**" && value ~ /^Nothing in the project/) nothing_to_set = 1
                    if (label == "**Since**" && value !~ /^[0-9]+\.[0-9]+\.[0-9]+$/) err("**Since** has to be a version like 5.9.0")
                    if (label == "**Where**") {
                        if (index(value, "`CI/CD variable`")) err("CI/CD variable is plain text in the at a glance table")
                        if (strip_code(value) ~ /[A-Za-z0-9_\/-]+\.(sh|ya?ml)/) err("file names in the at a glance table go in backticks")
                    }
                } else {
                    if (glance_rows != "**You set**,**Where**,**Default**,**Cluster**" && glance_rows != "**You set**,**Where**,**Default**,**Cluster**,**Since**") err("at a glance rows have to be **You set**, **Where**, **Default**, **Cluster** and, for a later feature, **Since**")
                    glance = 0; glance_seen = 1
                }
            }

            prev = line
            if (line != "") last_nonblank = line
        }
        END {
            if (mode != "all") exit
            if (fence) print file ":" NR ": code block not closed"
            if (comment) print file ":" NR ": HTML comment not closed"
            if (callouts > 2) print file ": more than two callouts"
            if (group != "none" && (h2count == 0 || h2[h2count] != "Related pages")) print file ": the last ## section has to be Related pages"
            if (group == "Guides") {
                if (!glance_seen) print file ": guide without the at a glance table"
                if (nothing_to_set) for (i = 1; i <= h2count; i++) if (h2[i] == "Setup" || h2[i] == "Options") print file ": a guide with nothing to set in the project has no ## " h2[i]
                order = "Setup|Options|What happens during the deployment|Related pages"
                n = split(order, allowed, "|"); position = 0
                for (i = 1; i <= h2count; i++) {
                    found = 0
                    for (j = position + 1; j <= n; j++) if (h2[i] == allowed[j]) { found = j; break }
                    if (!found) { print file ": ## " h2[i] " is not a guide section or is out of order (Setup, Options, What happens during the deployment, Related pages)"; continue }
                    position = found
                }
            }
        }
    ' "$1"
}

check_file() {
    local FILE="$1" MODE="$2" GROUP="$3" KIND LINE A B C TARGET PATH_PART ANCHOR RESOLVED TITLE T R CELL1 CELL2 CELL3

    if [ "${MODE}" = all ] && { [ "${GROUP}" = Guides ] || [ "${GROUP}" = "Getting started" ]; }; then
        TITLE="$(sed -n 3p "${FILE}" | sed 's/^# //')"
        section_of docs/reference/deployment-checks.md "${TITLE}" > "${WORK}/checks"
        section_of docs/reference/leftover-resources.md "${TITLE}" > "${WORK}/resources"
        if [ "${GROUP}" = Guides ]; then
            cp docs/reference/variables.md "${WORK}/variables" 2> /dev/null || : > "${WORK}/variables"
        else
            section_of docs/reference/variables.md "${TITLE}" > "${WORK}/variables"
        fi
    fi

    while IFS="${SEP}" read -r KIND LINE A B; do
        case "${KIND}" in
            LINK)
                TARGET="${A}"
                case "${TARGET}" in
                    *github.com/shopsys/project-base*)
                        [ "${MODE}" = all ] || continue
                        problem "${FILE}:${LINE}: link to ${TARGET}, link to project-base in the shopsys/shopsys repository: https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/..."
                        continue ;;
                    *github.com/shopsys/shopsys/blob/*|*github.com/shopsys/shopsys/tree/*)
                        [ "${MODE}" = all ] || continue
                        case "${TARGET}" in
                            *github.com/shopsys/shopsys/blob/HEAD/*|*github.com/shopsys/shopsys/tree/HEAD/*) ;;
                            *) problem "${FILE}:${LINE}: link to ${TARGET}, a link into shopsys/shopsys goes to HEAD (the default branch), not to a branch or a commit" ;;
                        esac
                        continue ;;
                    http://*|https://*|mailto:*) continue ;;
                esac
                PATH_PART="${TARGET%%#*}"
                ANCHOR=""
                [[ "${TARGET}" == *"#"* ]] && ANCHOR="${TARGET#*#}"
                if [ -z "${PATH_PART}" ]; then
                    RESOLVED="${FILE}"
                else
                    RESOLVED="$(dirname "${FILE}")/${PATH_PART}"
                fi
                if [ ! -e "${RESOLVED}" ]; then
                    problem "${FILE}:${LINE}: link to ${TARGET}, ${PATH_PART} does not exist"
                elif [ -n "${ANCHOR}" ] && [[ "${RESOLVED}" == *.md ]] && ! anchors_of "${RESOLVED}" | grep -Fqx -- "${ANCHOR}"; then
                    problem "${FILE}:${LINE}: link to ${TARGET}, the anchor #${ANCHOR} does not exist"
                fi
                ;;
            ROW)
                case "${A}" in
                    Check)
                        has_line "${WORK}/checks" "${B}" || problem "${FILE}:${LINE}: check row is not a row of the group ${TITLE} in docs/reference/deployment-checks.md (the rows are identical copies)"
                        ;;
                    Resource)
                        has_line "${WORK}/resources" "${B}" || problem "${FILE}:${LINE}: resources row is not a row of the group ${TITLE} in docs/reference/leftover-resources.md (the rows are identical copies)"
                        ;;
                    Variable)
                        T="${B#| }"
                        CELL1="${T%% | *}"
                        R="${T#* | }"
                        CELL2="${R%% | *}"
                        R="${R#* | }"
                        CELL3="${R%% | *}"
                        has_prefix "${WORK}/variables" "| ${CELL1} | ${CELL2} | ${CELL3} | " || problem "${FILE}:${LINE}: variables row is not in docs/reference/variables.md$([ "${GROUP}" = "Getting started" ] && echo " in the group ${TITLE}") with the same first three cells: ${CELL1}"
                        ;;
                esac
                ;;
            H2)
                case "${A}" in
                    Stages|"Related pages") ;;
                    "Variables read by deploy-project.sh of the project") [ "${FILE}" = docs/reference/variables.md ] || problem "${FILE}:${LINE}: ## ${A} belongs to docs/reference/variables.md only" ;;
                    *) has_line "${WORK}/titles" "${A}" || problem "${FILE}:${LINE}: ## ${A} is not the title of a page" ;;
                esac
                ;;
            LOG)
                if [ ! -f "${A}" ]; then
                    problem "${FILE}:${LINE}: log example from ${A}, which does not exist"
                elif ! grep -Fqx -- "${B}" "${A}"; then
                    problem "${FILE}:${LINE}: log line not in ${A}: ${B}"
                fi
                ;;
            *)
                problem "${KIND}${LINE:+${SEP}${LINE}}"
                ;;
        esac
    done < <(scan "${FILE}" "${MODE}" "${GROUP}")
}

docs_pages > "${WORK}/pages"
while IFS= read -r FILE; do sed -n 3p "${FILE}" | sed 's/^# //'; done < "${WORK}/pages" > "${WORK}/titles"

[ -f README.md ] && check_file README.md all none

while IFS= read -r FILE; do
    case "${FILE}" in
        docs/getting-started/*) check_file "${FILE}" all "Getting started" ;;
        docs/guides/*) check_file "${FILE}" all "Guides" ;;
        docs/reference/*) check_file "${FILE}" all "Reference" ;;
    esac
done < "${WORK}/pages"

while IFS= read -r FILE; do
    problem "${FILE}: not in docs/getting-started, docs/guides or docs/reference"
done < <(docs_elsewhere)

[ -f UPGRADE.md ] && check_file UPGRADE.md links none

# Messages of deploy/ link a page by its full URL, comments refer to it by its path
if [ -d deploy ]; then
    URL_BASE="https://github.com/shopsys/deployment/blob/HEAD/"

    while IFS= read -r MATCH; do
        problem "${MATCH%%:*}:$(cut -d: -f2 <<< "${MATCH}"): refers to README.md, refer to the page in docs/ by its path in a comment and by its URL in a message"
    done < <(grep -rn 'README' deploy/ 2> /dev/null)

    while IFS= read -r MATCH; do
        FILE="${MATCH%%:*}"
        REST="${MATCH#*:}"
        LINE="${REST%%:*}"
        TEXT="${REST#*:}"
        if [[ "${TEXT}" == *"https://github.com/shopsys/deployment/"* ]]; then
            if [[ "${TEXT}" =~ https://github\.com/shopsys/deployment/blob/HEAD/(docs/[A-Za-z0-9/_-]+\.md)(.?) ]]; then
                [ -f "${BASH_REMATCH[1]}" ] || problem "${FILE}:${LINE}: refers to ${BASH_REMATCH[1]}, which does not exist"
                case "${BASH_REMATCH[2]}" in
                    ""|'"'|"'") ;;
                    *) problem "${FILE}:${LINE}: the URL of the page is followed by \"${BASH_REMATCH[2]}\", it has to be the last thing on its line, without punctuation" ;;
                esac
            else
                problem "${FILE}:${LINE}: link to the documentation has to be ${URL_BASE}docs/<group>/<page>.md"
            fi
        elif [[ "${TEXT}" =~ ^[[:space:]]*# ]]; then
            while [[ "${TEXT}" =~ (docs/[A-Za-z0-9/_-]+\.md) ]]; do
                [ -f "${BASH_REMATCH[1]}" ] || problem "${FILE}:${LINE}: refers to ${BASH_REMATCH[1]}, which does not exist"
                TEXT="${TEXT#*"${BASH_REMATCH[1]}"}"
            done
        else
            problem "${FILE}:${LINE}: a printed message refers to a page by its path, link it by ${URL_BASE}docs/<group>/<page>.md"
        fi
    done < <(grep -rnE 'docs/[A-Za-z0-9/_-]+\.md|github\.com/shopsys/deployment/' deploy/ 2> /dev/null)
fi

if [ "${PROBLEMS}" -gt 0 ]; then
    echo "${PROBLEMS} problem(s) found"
    exit 1
fi

echo "No problems found"
