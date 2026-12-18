/* Compiles every .cls under src/ into the directory given by -param (r-code for the release library). */
var character cOut.
var integer iFail.
cOut = session:parameter.
propath = "src," + propath.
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
            compile value(cFull) save into value(cOut) no-error.
            if compiler:error then
            do:
                iFail = iFail + 1.
                message "FAILED" cFull error-status:get-message(1).
            end.
        end.
    end.
    input close.
end procedure.
run Walk("src").
message "compile failures:" iFail.
if iFail > 0 then quit.
