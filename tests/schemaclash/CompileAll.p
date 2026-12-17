/* Compiles every .cls under src/ (the shipped library) with the clash database connected; any failure is printed. */
define variable iFail as integer no-undo.
define variable iOk   as integer no-undo.
propath = "src," + propath.
run Walk("src").
message "compiled" iOk "failed" iFail.
if iFail > 0 then quit.

procedure Walk:
    define input parameter pcDir as character no-undo.
    define variable cName as character no-undo.
    define variable cFull as character no-undo.
    define variable cAttr as character no-undo.
    input from os-dir(pcDir).
    repeat:
        import cName cFull cAttr.
        if cName = "." or cName = ".." then next.
        if index(cAttr, "D") > 0 then run Walk(cFull).
        else if cName matches "*.cls" then
        do:
            compile value(cFull) no-error.
            if compiler:error then
            do:
                iFail = iFail + 1.
                message "FAILED" cFull skip compiler:get-message(1).
            end.
            else iOk = iOk + 1.
        end.
    end.
    input close.
end procedure.
