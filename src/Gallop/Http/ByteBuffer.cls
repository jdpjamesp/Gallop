/* Growable byte buffer over a MEMPTR. Bulk copies only; capacity grows geometrically. */
block-level on error undo, throw.

class Gallop.Http.ByteBuffer:

    define private variable mBuf as memptr no-undo.
    define private variable iCapacity as int64 no-undo.

    define public property Size as int64 no-undo
        get.
        private set.

    /* Total bytes currently allocated by all live ByteBuffers. Leak diagnostic: tests assert it
       returns to its baseline once every buffer is out of scope or deleted. */
    define public static property AllocatedBytes as int64 no-undo
        get.
        private set.

    /* For classes that must own a raw MEMPTR for speed (inflate, checksum tables): report its size here so
       leak tests see it. Pass +n when allocating and -n when freeing. */
    method public static void Track(piDelta as int64):
        AllocatedBytes = AllocatedBytes + piDelta.
    end method.

    constructor public ByteBuffer():
        this-object(8192).
    end constructor.

    constructor public ByteBuffer(piInitialCapacity as int64):
        iCapacity = maximum(piInitialCapacity, 1).
        set-size(mBuf) = iCapacity.
        AllocatedBytes = AllocatedBytes + iCapacity.
        Size = 0.
    end constructor.

    destructor public ByteBuffer():
        AllocatedBytes = AllocatedBytes - iCapacity.
        iCapacity = 0.
        set-size(mBuf) = 0.
    end destructor.

    /* Ensure room for piExtra more bytes, growing by doubling. Existing data is preserved. */
    method public void Reserve(piExtra as int64):
        define variable iNeeded  as int64  no-undo.
        define variable iNewCap  as int64  no-undo.
        define variable mNew     as memptr no-undo.
        iNeeded = Size + piExtra.
        if iNeeded <= iCapacity then return.
        iNewCap = iCapacity.
        do while iNewCap < iNeeded:
            iNewCap = iNewCap * 2.
        end.
        /* MEMPTR assignment shares the pointer (and locals are freed on exit), so copy the bytes. */
        do on error undo, throw:
            if Size > 0 then
            do:
                set-size(mNew) = Size.
                put-bytes(mNew, 1) = get-bytes(mBuf, 1, Size).
            end.
            set-size(mBuf) = 0.
            AllocatedBytes = AllocatedBytes - iCapacity.
            iCapacity = 0.
            set-size(mBuf) = iNewCap.
            assign AllocatedBytes = AllocatedBytes + iNewCap
                   iCapacity      = iNewCap.
            if Size > 0 then
                put-bytes(mBuf, 1) = get-bytes(mNew, 1, Size).
            finally:
                set-size(mNew) = 0.
            end finally.
        end.
    end method.

    /* Append piLength bytes of pmSource starting at 1-based piOffset. */
    method public void Append(pmSource as memptr, piOffset as int64, piLength as int64):
        if piLength <= 0 then return.
        Reserve(piLength).
        put-bytes(mBuf, Size + 1) = get-bytes(pmSource, piOffset, piLength).
        Size = Size + piLength.
    end method.

    method public void AppendBuffer(poOther as Gallop.Http.ByteBuffer):
        if poOther:Size = 0 then return.
        Reserve(poOther:Size).
        poOther:CopyTo(mBuf, Size + 1).
        Size = Size + poOther:Size.
    end method.

    method public void WriteTo(phSocket as handle):
        if Size > 0 then
            phSocket:write(mBuf, 1, Size).
    end method.

    /* Copy all bytes into pmTarget starting at 1-based piAt (caller guarantees room). */
    method public void CopyTo(pmTarget as memptr, piAt as int64):
        put-bytes(pmTarget, piAt) = get-bytes(mBuf, 1, Size).
    end method.

    /* Forget the contents but keep the allocation. */
    method public void Clear():
        Size = 0.
    end method.

    /* Append piLength bytes of poOther starting at 1-based piFrom (clamped to what exists). */
    method public void AppendSlice(poOther as Gallop.Http.ByteBuffer, piFrom as int64, piLength as int64):
        define variable iLen as int64 no-undo.
        iLen = minimum(piLength, poOther:Size - piFrom + 1).
        if iLen <= 0 then return.
        Reserve(iLen).
        poOther:CopySliceTo(mBuf, Size + 1, piFrom, iLen).
        Size = Size + iLen.
    end method.

    method public void CopySliceTo(pmTarget as memptr, piAt as int64, piFrom as int64, piLength as int64):
        put-bytes(pmTarget, piAt) = get-bytes(mBuf, piFrom, piLength).
    end method.

    /* Append text encoded in pcCodepage. */
    method public void AppendLongchar(plcData as longchar, pcCodepage as character):
        define variable mEncoded as memptr no-undo.
        if length(plcData, "RAW") = 0 then return.
        do on error undo, throw:
            copy-lob from plcData to mEncoded convert target codepage pcCodepage.
            Append(mEncoded, 1, get-size(mEncoded)).
            finally:
                set-size(mEncoded) = 0.
            end finally.
        end.
    end method.

    method public longchar AsLongchar(pcCodepage as character):
        define variable lcOut as longchar no-undo.
        this-object:AsLongcharTo(pcCodepage, output lcOut).
        return lcOut.
    end method.

    method public void AsLongcharTo(pcCodepage as character, output plcOut as longchar):
        define variable mExact as memptr no-undo.
        fix-codepage(plcOut) = "utf-8".
        if Size = 0 then return.
        /* COPY-LOB ... CONVERT ignores FOR on a MEMPTR and converts the whole thing, so
           hand it an exactly-sized copy (spare capacity is zero-filled and invalid). */
        do on error undo, throw:
            set-size(mExact) = Size.
            put-bytes(mExact, 1) = get-bytes(mBuf, 1, Size).
            copy-lob from mExact to plcOut convert source codepage pcCodepage.
            finally:
                set-size(mExact) = 0.
            end finally.
        end.
    end method.

    /* Convenience for short bodies/tests (limited to CHARACTER size). */
    method public character AsCharacter():
        return string(AsLongchar("utf-8")).
    end method.

    method public void SaveTo(pcFile as character):
        if Size = 0 then
            output to value(pcFile) binary.
        if Size = 0 then
        do:
            output close.
            return.
        end.
        copy-lob from mBuf starting at 1 for Size to file pcFile.
    end method.

end class.
