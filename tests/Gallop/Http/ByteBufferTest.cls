using OpenEdge.Core.Assert.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Support.Bytes.

block-level on error undo, throw.

class Gallop.Http.ByteBufferTest:

    @Test.
    method public void NewBufferIsEmpty():
        define variable oBuf as ByteBuffer no-undo.
        oBuf = new ByteBuffer().
        Assert:Equals(0, integer(oBuf:Size)).
    end method.

    @Test.
    method public void AppendAccumulatesBytes():
        define variable oBuf  as ByteBuffer no-undo.
        define variable mData as memptr     no-undo.
        oBuf = new ByteBuffer().
        mData = Bytes:Of("hello world").
        oBuf:Append(mData, 1, 5).
        oBuf:Append(mData, 6, 6).
        set-size(mData) = 0.
        Assert:Equals(11, integer(oBuf:Size)).
        Assert:Equals("hello world", oBuf:AsCharacter()).
    end method.

    @Test.
    method public void AppendWithOffsetCopiesOnlyTheRange():
        define variable oBuf  as ByteBuffer no-undo.
        define variable mData as memptr     no-undo.
        oBuf = new ByteBuffer().
        mData = Bytes:Of("abcdef").
        oBuf:Append(mData, 3, 2).
        set-size(mData) = 0.
        Assert:Equals("cd", oBuf:AsCharacter()).
    end method.

    @Test.
    method public void GrowsBeyondInitialCapacityWithoutLosingData():
        define variable oBuf  as ByteBuffer no-undo.
        define variable mData as memptr     no-undo.
        define variable i     as integer    no-undo.
        oBuf = new ByteBuffer(4).
        mData = Bytes:Of("0123456789").
        do i = 1 to 100:
            oBuf:Append(mData, 1, 10).
        end.
        set-size(mData) = 0.
        Assert:Equals(1000, integer(oBuf:Size)).
        Assert:Equals("0123456789", substring(oBuf:AsCharacter(), 991, 10)).
    end method.

    @Test.
    method public void AsLongcharDecodesUtf8():
        define variable oBuf  as ByteBuffer no-undo.
        define variable mData as memptr     no-undo.
        define variable lcOut as longchar   no-undo.
        oBuf = new ByteBuffer().
        /* U+00E9 as UTF-8: C3 A9 */
        set-size(mData) = 2.
        put-byte(mData, 1) = 195.
        put-byte(mData, 2) = 169.
        oBuf:Append(mData, 1, 2).
        set-size(mData) = 0.
        fix-codepage(lcOut) = "utf-8".
        lcOut = oBuf:AsLongchar("utf-8").
        Assert:Equals(1, length(lcOut, "CHARACTER")).
        Assert:Equals(2, length(lcOut, "RAW")).
    end method.

end class.
