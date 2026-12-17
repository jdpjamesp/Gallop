/* Keeps the names that are not OpenEdge keywords (keywords cannot be field names): -param "<in.txt>;<out.txt>" */
define variable cIn  as character no-undo.
define variable cOut as character no-undo.
define variable cName as character no-undo.
cIn  = entry(1, session:parameter, ";").
cOut = entry(2, session:parameter, ";").
input from value(cIn).
output to value(cOut).
repeat:
    import unformatted cName.
    cName = trim(cName).
    if cName <> "" and keyword-all(cName) = ? then put unformatted cName skip.
end.
output close.
input close.
