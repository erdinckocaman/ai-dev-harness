# harness-versions.sh — the reader of the table of the Harness versions in the interface document
# (docs/harness-interface.md, "The Harness version and the contract version").
#
# The one place that reads the table: each check that needs the table sources this file. Runs on
# bash 3.2, with the BSD tools and the GNU tools.
#
#   harness_versions <document>  prints one line "<version>|<value>" for each row of the table, in
#                                the order of the document: the text of the cell of the first
#                                column ("Harness version") and of the cell of the column
#                                $HARNESS_VERSIONS_COLUMN, with no space or tab at the start or the
#                                end. A cell that the row does not have is empty. It returns 0; 3
#                                when the document has no table; and 4 when the header row of the
#                                table has no cell $HARNESS_VERSIONS_COLUMN.
#   harness_versions_fault <status> <document>
#                                prints the finding of a check for the status 3 or 4 of
#                                harness_versions on the document, and returns 0; returns 1 for
#                                each other status, with no output.
#
# The table is the first one whose header row has the first cell "Harness version". It ends at the
# first line that does not start with "|". A line in a fenced block is no part of a table. The
# reader compares bytes (LC_ALL=C). The caller checks that the document exists. Of each value, the
# reader checks nothing: the interface check holds the value set.

HARNESS_VERSIONS_COLUMN='Accepts the spec folders of the version before'

harness_versions() {
  LC_ALL=C awk -v name="$HARNESS_VERSIONS_COLUMN" '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    BEGIN { FS = "|"; status = 3 }
    table == 1 { table = 2; if ($0 ~ /^\|[-|: ]*$/) next }
    table == 2 && /^\|/ { print trim($2) "|" trim($column); next }
    table == 2 { exit }
    /^```/ { fence = !fence; next }
    fence { next }
    /^\|/ && trim($2) == "Harness version" {
      for (i = 3; i <= NF; i++) if (trim($i) == name) column = i
      status = 4
      if (!column) exit
      status = 0; table = 1
    }
    END { exit status }
  ' "$1"
}

harness_versions_fault() {
  case "$1" in
    3) echo "$2 has no table of the Harness versions (a header row with the first cell" \
      "'Harness version')" ;;
    4) echo "the table of the Harness versions in $2 has no column '$HARNESS_VERSIONS_COLUMN'" ;;
    *) return 1 ;;
  esac
}
