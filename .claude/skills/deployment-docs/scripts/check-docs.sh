#!/usr/bin/env bash
# Checks the mechanical rules of the documentation described in ../SKILL.md and changes nothing.
#
#   .claude/skills/deployment-docs/scripts/check-docs.sh [<repository root>]
#
# README.md and docs/**/*.md get every check, UPGRADE.md only the check of its links, deploy/ the references of its
# messages and comments to the documentation. Every problem is printed as <file>:<line>: <problem>, the exit status is 1
# when there is any. The rules that need judgement (truth, wording, what goes where) are not checked.

set -u

ROOT="${1:-.}"
cd "${ROOT}" || exit 2

SEP=$'\x1f'
PROBLEMS=0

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
    awk -v file="$1" -v mode="$2" -v group="$3" -v SEP="${SEP}" '
        function err(msg) { print file ":" NR ": " msg }
        function strip_code(s) { gsub(/`[^`]*`/, "", s); return s }
        BEGIN {
            fence = 0; comment = 0; callouts = 0; h2count = 0; glance = 0; table_header = ""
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
                if (line ~ /^## /) { h2[++h2count] = substr(line, 4) }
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
            if (line ~ /^\|[ ]*:?-+/ && prev ~ /^\|/) {
                if (line !~ /^\|( --- \|)+$/) err("table separator has to be | --- | without alignment")
                header = prev
                first = header; sub(/^\|[ ]*/, "", first); sub(/[ ]*\|.*/, "", first)
                if (first == "Variable" && header != "| Variable | Default | Set in | Description |") err("variables table needs the columns | Variable | Default | Set in | Description |")
                if (first == "Key" && header != "| Key | Default | Description |") err("keys table needs the columns | Key | Default | Description |")
                if (first == "Check" && header != "| Check | Stage | Result | Message in the log |") err("checks table needs the columns | Check | Stage | Result | Message in the log |")
                if (first == "Resource" && header != "| Resource | Left behind when | What the deployment does |") err("resources table needs the columns | Resource | Left behind when | What the deployment does |")
                if (header == "| At a glance | |") { glance = 1; glance_rows = "" }
            } else if (glance) {
                if (line ~ /^\|/) {
                    label = line; sub(/^\|[ ]*/, "", label); sub(/[ ]*\|.*/, "", label)
                    glance_rows = glance_rows (glance_rows == "" ? "" : ",") label
                } else {
                    if (glance_rows != "**You set**,**Where**,**Default**,**Cluster**") err("at a glance rows have to be **You set**, **Where**, **Default**, **Cluster**")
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
    local FILE="$1" MODE="$2" GROUP="$3" KIND LINE A B C TARGET PATH_PART ANCHOR RESOLVED

    while IFS="${SEP}" read -r KIND LINE A B; do
        case "${KIND}" in
            LINK)
                TARGET="${A}"
                case "${TARGET}" in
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

[ -f README.md ] && check_file README.md all none

while IFS= read -r FILE; do
    case "${FILE}" in
        docs/getting-started/*) check_file "${FILE}" all "Getting started" ;;
        docs/guides/*) check_file "${FILE}" all "Guides" ;;
        docs/reference/*) check_file "${FILE}" all "Reference" ;;
        *) problem "${FILE}: not in docs/getting-started, docs/guides or docs/reference" ;;
    esac
done < <(find docs -name '*.md' 2> /dev/null | LC_ALL=C sort)

[ -f UPGRADE.md ] && check_file UPGRADE.md links none

# Messages and comments of deploy/ refer to the documentation by the path of a page
if [ -d deploy ]; then
    while IFS= read -r MATCH; do
        problem "${MATCH%%:*}:$(cut -d: -f2 <<< "${MATCH}"): refers to README.md, refer to the page in docs/ by its path"
    done < <(grep -rn 'README' deploy/ 2> /dev/null)

    while IFS=: read -r FILE LINE PAGE; do
        [ -f "${PAGE}" ] || problem "${FILE}:${LINE}: refers to ${PAGE}, which does not exist"
    done < <(grep -rnoE 'docs/[A-Za-z0-9/_-]+\.md' deploy/ 2> /dev/null)
fi

if [ "${PROBLEMS}" -gt 0 ]; then
    echo "${PROBLEMS} problem(s) found"
    exit 1
fi

echo "No problems found"
