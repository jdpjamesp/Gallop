/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Percent-encoding (RFC 3986) of text as UTF-8. */
block-level on error undo, throw.

class Gallop.Http.Body.UrlEncoder:

    method public static character Encode(pcText as character):
        define variable mUtf as memptr no-undo.
        define variable lcText as longchar no-undo.
        define variable cOut as character no-undo.
        define variable i as integer no-undo.
        define variable iByte as integer no-undo.
        define variable cCh as character no-undo.
        define variable cHex as character no-undo.
        cHex = "0123456789ABCDEF".
        if pcText = ? or pcText = "" then return "".
        do on error undo, throw:
            lcText = pcText.
            copy-lob from lcText to mUtf convert target codepage "utf-8".
            do i = 1 to get-size(mUtf):
                iByte = get-byte(mUtf, i).
                cCh = chr(iByte).
                if (iByte >= 48 and iByte <= 57) or (iByte >= 65 and iByte <= 90) or (iByte >= 97 and iByte <= 122)
                   or iByte = 45 or iByte = 46 or iByte = 95 or iByte = 126 then
                    cOut = cOut + cCh.
                else
                    cOut = cOut + "%" + substring(cHex, integer(truncate(iByte / 16, 0)) + 1, 1) + substring(cHex, (iByte modulo 16) + 1, 1).
            end.
            finally:
                set-size(mUtf) = 0.
            end finally.
        end.
        return cOut.
    end method.

end class.
