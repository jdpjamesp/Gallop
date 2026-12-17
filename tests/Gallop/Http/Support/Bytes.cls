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

    /* A new ByteBuffer holding the bytes given as hex digits (at most 32000 bytes). */
    method public static Gallop.Http.ByteBuffer BufferFromHex(pcHex as character):
        define variable oBuf  as Gallop.Http.ByteBuffer no-undo.
        define variable mData as memptr no-undo.
        oBuf = new Gallop.Http.ByteBuffer(maximum(integer(length(pcHex) / 2), 1)).
        do on error undo, throw:
            set-size(mData) = integer(length(pcHex) / 2).
            put-bytes(mData, 1) = hex-decode(pcHex).
            oBuf:Append(mData, 1, get-size(mData)).
            finally:
                set-size(mData) = 0.
            end finally.
        end.
        return oBuf.
    end method.

    /* Upper-case hex MD5 of the buffer's bytes. */
    method public static character Md5Hex(poBuf as Gallop.Http.ByteBuffer):
        define variable mData as memptr no-undo.
        set-size(mData) = poBuf:Size.
        do on error undo, throw:
            poBuf:CopyTo(mData, 1).
            return string(hex-encode(message-digest("MD5", mData))).
            finally:
                set-size(mData) = 0.
            end finally.
        end.
    end method.

end class.
