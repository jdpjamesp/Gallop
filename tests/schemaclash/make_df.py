"""Writes a .df with two tables whose fields are named after every Gallop class and member (plus common words), so
compiling Gallop with that schema connected exposes any bare name that a database field could capture."""
import os, re, sys
names = {}
for dp, _, fs in os.walk("src"):
    for f in fs:
        if not f.endswith(".cls"):
            continue
        names[f[:-4].lower()] = f[:-4]
        t = open(os.path.join(dp, f), encoding="utf-8").read()
        for m in re.finditer(r"define\s+(?:public|private|protected|static|\s)*\s*(?:property|variable)\s+(\w+)", t, re.I):
            names.setdefault(m.group(1).lower(), m.group(1))
        for m in re.finditer(r"method\s+(?:public|private|protected|static|\s)*\w+(?:<[^>]*>)?\s+(\w+)\s*\(", t, re.I):
            names.setdefault(m.group(1).lower(), m.group(1))
for extra in ("url name body response version count source password username secure seq host port path query method headers "
              "client request cookie value size string content type date time id key code message error status result data").split():
    names.setdefault(extra, extra)
# usage: make_df.py names <out.txt>          write every candidate name
#        make_df.py df <out.df> <ok.txt>      write the .df using only the names in ok.txt (keywords removed by ABL)
cands = [n for k, n in names.items() if re.match(r"^[A-Za-z][A-Za-z0-9_]*$", n)]
if sys.argv[1] == "names":
    open(sys.argv[2], "w", newline="\n").write("\n".join(cands))
    sys.exit(0)
ok = set(open(sys.argv[3]).read().split())
fields = [n for n in cands if n in ok]
out = []
for tbl in ("clashone", "clashtwo"):
    out.append(f'ADD TABLE "{tbl}"\n  AREA "Schema Area"\n  DUMP-NAME "{tbl}"\n')
    for n in fields:
        out.append(f'ADD FIELD "{n}" OF "{tbl}" AS character\n  FORMAT "x(8)"\n  INITIAL ""\n  POSITION 2\n  MAX-WIDTH 16\n  ORDER 10\n')
    out.append(f'ADD INDEX "idx" ON "{tbl}"\n  AREA "Schema Area"\n  PRIMARY\n  INDEX-FIELD "{fields[0]}" ASCENDING\n')
out.append(".\nPSC\ncpstream=UTF-8\n.\n0000000000\n")
open(sys.argv[2], "w", encoding="utf-8", newline="\n").write("\n".join(out))
print(len(fields), "field names")
