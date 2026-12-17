/* Test helper: build MEMPTRs from strings. Callers must SET-SIZE(m) = 0 when done. */
block-level on error undo, throw.

class Gallop.Http.Support.Bytes:

    method public static memptr Of(pcData as character):
        define variable mData as memptr no-undo.
        set-size(mData) = length(pcData, "RAW").
        if length(pcData, "RAW") > 0 then
            put-string(mData, 1, length(pcData, "RAW")) = pcData.
        return mData.
    end method.

end class.
