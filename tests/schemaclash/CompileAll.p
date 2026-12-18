/* Compiles every .cls under src/ (the shipped library) with the clash database connected; any failure is printed. */
var integer iFail.
var integer iOk.
propath = "src," + propath.
run Walk("src").
message "compiled" iOk "failed" iFail.
if iFail > 0 then quit.

procedure Walk:
    define input parameter pcDir as character no-undo.
    var character cName.
    var character cFull.
    var character cAttr.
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
