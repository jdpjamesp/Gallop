/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* application/x-www-form-urlencoded fields, in the order added (duplicates allowed). */
using Gallop.Http.Body.FormData.

block-level on error undo, throw.

class Gallop.Http.Body.FormData:

    define private temp-table ttField no-undo
        field seq   as integer
        field fldName as character
        field fldValue as character
        index idx is primary unique seq.

    define private variable iNext as integer no-undo initial 1.

    method public FormData Add(pcName as character, pcValue as character):
        create ttField.
        assign ttField.seq   = iNext
               ttField.fldName  = pcName
               ttField.fldValue = pcValue
               iNext         = iNext + 1.
        return this-object.
    end method.

    method public character Encoded():
        define variable cOut as character no-undo.
        for each ttField by ttField.seq:
            cOut = cOut + (if cOut = "" then "" else "&")
                 + Gallop.Http.Body.UrlEncoder:Encode(ttField.fldName) + "="
                 + Gallop.Http.Body.UrlEncoder:Encode(ttField.fldValue).
        end.
        return cOut.
    end method.

end class.
