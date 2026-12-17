/* Pure-ABL inflate: vectors produced with Python's gzip/zlib (see tests/Gallop/Http/Compression/README note in the
   class comment of Inflater). Large inputs (window sliding, output flushes) are covered by the integration tests. */
using OpenEdge.Core.Assert.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Compression.Inflater.
using Gallop.Http.Support.Bytes.

block-level on error undo, throw.

class Gallop.Http.Compression.InflaterTest:

    define private variable oInf as Inflater no-undo.
    define private variable cGzHello as character no-undo.
    define private variable cZlHello as character no-undo.
    define private variable cRawHello as character no-undo.
    define private variable cFixedHello as character no-undo.
    define private variable cGzDyn as character no-undo.
    define private variable cZlDyn as character no-undo.
    define private variable cRawDyn as character no-undo.
    define private variable cZlStored as character no-undo.
    define private variable cGzRuns as character no-undo.
    define private variable cGzMulti as character no-undo.
    define private variable cGzPad as character no-undo.
    define private variable cGzEmpty as character no-undo.
    define private variable cGzCorrupt as character no-undo.
    define private variable cGzTrunc as character no-undo.
    define private variable cGzBadCrc as character no-undo.
    define private variable cGzBadSize as character no-undo.
    define private variable cZlBadAdler as character no-undo.
    define private variable cBadMagic as character no-undo.
    define private variable cGzNamed as character no-undo.
    define private variable cMd5Dyn as character no-undo.
    define private variable iLenDyn as integer no-undo.
    define private variable cMd5Runs as character no-undo.
    define private variable iLenRuns as integer no-undo.
    define private variable cMd5Rnd as character no-undo.
    define private variable iLenRnd as integer no-undo.

    constructor public InflaterTest():
        oInf = new Inflater().
        cGzHello = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F6D253381D000000".
        cZlHello = "78DACB48CDC9C957C8C04E0200A3100AE5".
        cRawHello = "CB48CDC9C957C8C04E0200".
        cFixedHello = "7801CB48CDC9C957C8C04E0200A3100AE5".
        cGzDyn = "1F8B08000000000002FF6D56816EEB3008FC95FC5AB2598BF59A34DA1A29EAD73FF019389C4A6BD6D8701C70D87D6EF5"
            + "EBF7B94F7FF5679BA7677FB3FFBFEB737ACDE7545EF3F4D6872E1C753A8FBFFA90FDB6F65D1EAF70FD371FC73C956EF0"
            + "336F020BF0458DCD733FDD2381D9CBFC3856840344736E0FFDBCD6BBADC13DE66DF98E57A3DF52696E602859C00FF866"
            + "5E9F6271D54E197B6DADC30242C100C3181A0AC5D8ED0B8CE41516B0C6D3726949091B31923F091D60BAC3C1B103CCBE"
            + "042CF1423CAB3B68620D262D8C6529E15AB59125EF68668580AE1AC9805E71C8464D7972295C2A626D0D8AC22C8CCD71"
            + "1B1610CCAB673894909FA5C747B6D97B3BF5CFDE2C4C2146528456E450E49BD9216E561ADE3CC528DF7EF258809DD46A"
            + "892E50FE5A63D46EEDBEA63A03102C8457D316AA279C781C265373CBF11BA8F1659D5A341F91D575B8786E882F25F433"
            + "20816FB1300CDE68AFDF97A020A43753CC726F1BD08FFA49EB99419E5B14623BB3C2BAE3768EB8570D3A4A3093C028DE"
            + "D7EF0A4457ADA03D5CF71D0FD34C15FE5A2CFD200EB2BD95029B3CD247920ACD8E97B60C9230DDB5DE0E47A4D660A575"
            + "1364415626A1DD064D93B396F0380723EB03E9EDC35561D47B9CFDB4EBA5839F9F054617427337B35851825E896863B9"
            + "DF3DE361B67242CB9D32DE5C6C710CF5798C545D5E74F9BDE3EE6A8682805D9341BA0ABDDE2ED9FD3E74F7447603D5C4"
            + "1574E836758E4FA6C2E7110F1FC0BA5796DA703D0F11E078F5A2B88E5346CB70960E932E4EF6D54AC4A29D8D2988F31D"
            + "0638CEC07FBFC47623E6F70B8F4A1EA26892CBEBA8265B6CA28831CA7494608164A056A94B3ED4C8860EFCFCB30C1220"
            + "A58A0B95A817EF6A8BD4F968305D31A4FA9296FC4756BE6CF8848A63355F8F478D54222F16B6CDFB7FB814DB26770A00"
            + "00".
        cZlDyn = "78DA6D56816EEB3008FC95FC5AB2598BF59A34DA1A29EAD73FF019389C4A6BD6D8701C70D87D6EF5EBF7B94F7FF5679B"
            + "A7677FB3FFBFEB737ACDE7545EF3F4D6872E1C753A8FBFFA90FDB6F65D1EAF70FD371FC73C956EF0336F020BF0458DCD"
            + "733FDD2381D9CBFC3856840344736E0FFDBCD6BBADC13DE66DF98E57A3DF52696E602859C00FF8665E9F6271D54E197B"
            + "6DADC30242C100C3181A0AC5D8ED0B8CE41516B0C6D3726949091B31923F091D60BAC3C1B103CCBE042CF1423CAB3B68"
            + "620D262D8C6529E15AB59125EF68668580AE1AC9805E71C8464D7972295C2A626D0D8AC22C8CCD711B1610CCAB673894"
            + "909FA5C747B6D97B3BF5CFDE2C4C2146528456E450E49BD9216E561ADE3CC528DF7EF258809DD46A892E50FE5A63D46E"
            + "EDBEA63A03102C8457D316AA279C781C265373CBF11BA8F1659D5A341F91D575B8786E882F25F43320816FB1300CDE68"
            + "AFDF97A020A43753CC726F1BD08FFA49EB99419E5B14623BB3C2BAE3768EB8570D3A4A3093C028DED7EF0A4457ADA03D"
            + "5CF71D0FD34C15FE5A2CFD200EB2BD95029B3CD247920ACD8E97B60C9230DDB5DE0E47A4D660A5751364415626A1DD06"
            + "4D93B396F0380723EB03E9EDC35561D47B9CFDB4EBA5839F9F054617427337B35851825E896863B9DF3DE361B67242CB"
            + "9D32DE5C6C710CF5798C545D5E74F9BDE3EE6A8682805D9341BA0ABDDE2ED9FD3E74F7447603D5C41574E836758E4FA6"
            + "C2E7110F1FC0BA5796DA703D0F11E078F5A2B88E5346CB70960E932E4EF6D54AC4A29D8D2988F31D0638CEC07FBFC476"
            + "23E6F70B8F4A1EA26892CBEBA8265B6CA28831CA7494608164A056A94B3ED4C8860EFCFCB30C1220A58A0B95A817EF6A"
            + "8BD4F968305D31A4FA9296FC4756BE6CF8848A63355F8F478D54222F16B6CDFB7F4BD7CC3D".
        cRawDyn = "6D56816EEB3008FC95FC5AB2598BF59A34DA1A29EAD73FF019389C4A6BD6D8701C70D87D6EF5EBF7B94F7FF5679BA767"
            + "7FB3FFBFEB737ACDE7545EF3F4D6872E1C753A8FBFFA90FDB6F65D1EAF70FD371FC73C956EF0336F020BF0458DCD733F"
            + "DD2381D9CBFC3856840344736E0FFDBCD6BBADC13DE66DF98E57A3DF52696E602859C00FF8665E9F6271D54E197B6DAD"
            + "C30242C100C3181A0AC5D8ED0B8CE41516B0C6D3726949091B31923F091D60BAC3C1B103CCBE042CF1423CAB3B68620D"
            + "262D8C6529E15AB59125EF68668580AE1AC9805E71C8464D7972295C2A626D0D8AC22C8CCD711B1610CCAB673894909F"
            + "A5C747B6D97B3BF5CFDE2C4C2146528456E450E49BD9216E561ADE3CC528DF7EF258809DD46A892E50FE5A63D46EEDBE"
            + "A63A03102C8457D316AA279C781C265373CBF11BA8F1659D5A341F91D575B8786E882F25F43320816FB1300CDE68AFDF"
            + "97A020A43753CC726F1BD08FFA49EB99419E5B14623BB3C2BAE3768EB8570D3A4A3093C028DED7EF0A4457ADA03D5CF7"
            + "1D0FD34C15FE5A2CFD200EB2BD95029B3CD247920ACD8E97B60C9230DDB5DE0E47A4D660A5751364415626A1DD064D93"
            + "B396F0380723EB03E9EDC35561D47B9CFDB4EBA5839F9F054617427337B35851825E896863B9DF3DE361B67242CB9D32"
            + "DE5C6C710CF5798C545D5E74F9BDE3EE6A8682805D9341BA0ABDDE2ED9FD3E74F7447603D5C41574E836758E4FA6C2E7"
            + "110F1FC0BA5796DA703D0F11E078F5A2B88E5346CB70960E932E4EF6D54AC4A29D8D2988F31D0638CEC07FBFC47623E6"
            + "F70B8F4A1EA26892CBEBA8265B6CA28831CA7494608164A056A94B3ED4C8860EFCFCB30C1220A58A0B95A817EF6A8BD4"
            + "F968305D31A4FA9296FC4756BE6CF8848A63355F8F478D54222F16B6CDFB7F".
        cZlStored = "7801012C01D3FE3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C"
            + "3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C"
            + "3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C"
            + "3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C"
            + "3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C"
            + "3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C"
            + "3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C3C599B4651".
        cGzRuns = "1F8B08000000000002FF4B4C1C05230E24258F22221100DD30301020030000".
        cGzMulti = "1F8B08000000000002FFCB48CDC9C9570000F6F981ED060000001F8B08000000000002FF2BCF2FCA4901004311773A05"
            + "000000".
        cGzPad = "1F8B08000000000002FFCB48CDC9C9570000F6F981ED06000000000000".
        cGzEmpty = "1F8B08000000000002FF03000000000000000000".
        cGzCorrupt = "1F8B08000000000002FF6D56816EEB3008FC95FC5AB2598BF59A34DA1A29EAD73FF019389C4A6BD6D8701C70D87D6EF5"
            + "EBF7B94F7FF5679BA7677FB3FFBFEB737ACDE7545EF3F4D6872E1C753A8FBFFA90FDB6F65D1EAF70FD371FC73C956EF0"
            + "336F020BF0458DCD733FDD2381D9CBFC3856840344736E0FFDBCD6BBADC13DE66DF98E57A3DF52696E602859C00FF866"
            + "5E9F6271D54E197B6DADC30242C100C3181A0AC5D8ED0B8CE41516B0C6D3726949091B31923F091D60BAC3C1B103CCBE"
            + "042CF1423CAB3B68620D262D8C6529E15AB59125EF68668580AE1AC9805E71C8464D7972295C2A626D0D8AC22C8CCD71"
            + "1B1610CCAB673894909FA5C747B6D97B3BF5CFDE2C4C2146528456E450E49BD9216E561ADE3CC528DF7EF258809DD46A"
            + "892E50FE5A63D46EEDBEA63A03102C8457D316AA279C781C265373CBF11BA8F1659D5A341F91D575B8786E882F25F433"
            + "DF816FB1300CDE68AFDF97A020A43753CC726F1BD08FFA49EB99419E5B14623BB3C2BAE3768EB8570D3A4A3093C028DE"
            + "D7EF0A4457ADA03D5CF71D0FD34C15FE5A2CFD200EB2BD95029B3CD247920ACD8E97B60C9230DDB5DE0E47A4D660A575"
            + "1364415626A1DD064D93B396F0380723EB03E9EDC35561D47B9CFDB4EBA5839F9F054617427337B35851825E896863B9"
            + "DF3DE361B67242CB9D32DE5C6C710CF5798C545D5E74F9BDE3EE6A8682805D9341BA0ABDDE2ED9FD3E74F7447603D5C4"
            + "1574E836758E4FA6C2E7110F1FC0BA5796DA703D0F11E078F5A2B88E5346CB70960E932E4EF6D54AC4A29D8D2988F31D"
            + "0638CEC07FBFC47623E6F70B8F4A1EA26892CBEBA8265B6CA28831CA7494608164A056A94B3ED4C8860EFCFCB30C1220"
            + "A58A0B95A817EF6A8BD4F968305D31A4FA9296FC4756BE6CF8848A63355F8F478D54222F16B6CDFB7FB814DB26770A00"
            + "00".
        cGzTrunc = "1F8B08000000000002FF6D56816EEB3008FC95FC5AB2598BF59A34DA1A29EAD73FF019389C4A6BD6D8701C70D87D6EF5"
            + "EBF7B94F7FF5679BA7677FB3FFBFEB737ACDE7545EF3F4D6872E1C753A8FBFFA90FDB6F65D1EAF70FD371FC73C956EF0"
            + "336F020BF0458DCD733FDD2381D9CBFC3856840344736E0FFDBCD6BBADC13DE66DF98E57A3DF52696E602859C00FF866"
            + "5E9F6271D54E197B6DADC30242C100C3181A0AC5D8ED0B8CE41516B0C6D3726949091B31923F091D60BAC3C1B103CCBE"
            + "042CF1423CAB3B68620D262D8C6529E15AB59125EF68668580AE1AC9805E71C8464D7972295C2A626D0D8AC22C8CCD71"
            + "1B1610CCAB673894909FA5C747B6D97B3BF5CFDE2C4C2146528456E450E49BD9216E561ADE3CC528DF7EF258809DD46A"
            + "892E50FE5A63D46EEDBEA63A03102C8457D316AA279C781C265373CBF11BA8F1659D5A341F91D575B8786E882F25F433".
        cGzBadCrc = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F7D253381D000000".
        cGzBadSize = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F6D253381C000000".
        cZlBadAdler = "78DACB48CDC9C957C8C04E0200A3100AE4".
        cBadMagic = "1F8C08000000000002FFCB48CDC9C957C8C04E0200F6D253381D000000".
        cGzNamed = "1F8B08080100000002FF66696C652E74787400CB48CDC9C957C8C04E0200F6D253381D000000".
        cMd5Dyn = "4F2377EE6391E7930C8FF53558F59F10".
        iLenDyn = 2679.
        cMd5Runs = "23115C9FE8B0BDFA2EA801F172B4F601".
        iLenRuns = 800.
        cMd5Rnd = "BBEF8EDCA48E088A4829ABB51478B94B".
        iLenRnd = 300.
    end constructor.

    method private ByteBuffer Hex(pcHex as character):
        return Bytes:BufferFromHex(pcHex).
    end method.

    /* ---- the three framings, each block type ---- */

    @Test.
    method public void GunzipDecodesAFixedHuffmanMember():
        define variable oOut as ByteBuffer no-undo.
        oOut = oInf:Gunzip(Hex(cGzHello)).
        Assert:Equals("hello hello hello hello hello", oOut:AsCharacter()).
    end method.

    @Test.
    method public void ZlibDecodesAndVerifiesAdler():
        Assert:Equals("hello hello hello hello hello", oInf:Zlib(Hex(cZlHello)):AsCharacter()).
    end method.

    @Test.
    method public void RawDeflateDecodes():
        Assert:Equals("hello hello hello hello hello", oInf:Raw(Hex(cRawHello)):AsCharacter()).
    end method.

    @Test.
    method public void ForcedFixedHuffmanBlockDecodes():
        Assert:Equals("hello hello hello hello hello", oInf:Zlib(Hex(cFixedHello)):AsCharacter()).
    end method.

    @Test.
    method public void HttpDeflateAcceptsZlibWrappedAndRawStreams():
        Assert:Equals("hello hello hello hello hello", oInf:Deflate(Hex(cZlHello)):AsCharacter()).
        Assert:Equals("hello hello hello hello hello", oInf:Deflate(Hex(cRawHello)):AsCharacter()).
    end method.

    @Test.
    method public void DynamicHuffmanBlocksDecodeInAllFramings():
        define variable oOut as ByteBuffer no-undo.
        oOut = oInf:Gunzip(Hex(cGzDyn)).
        Assert:Equals(iLenDyn, integer(oOut:Size)).
        Assert:Equals(cMd5Dyn, Bytes:Md5Hex(oOut)).
        Assert:Equals(cMd5Dyn, Bytes:Md5Hex(oInf:Zlib(Hex(cZlDyn)))).
        Assert:Equals(cMd5Dyn, Bytes:Md5Hex(oInf:Raw(Hex(cRawDyn)))).
    end method.

    @Test.
    method public void StoredBlocksAreCopied():
        define variable oOut as ByteBuffer no-undo.
        oOut = oInf:Zlib(Hex(cZlStored)).
        Assert:Equals(iLenRnd, integer(oOut:Size)).
        Assert:Equals(cMd5Rnd, Bytes:Md5Hex(oOut)).
    end method.

    @Test.
    method public void OverlappingMatchesRepeatThePattern():
        define variable oOut as ByteBuffer no-undo.
        oOut = oInf:Gunzip(Hex(cGzRuns)).
        Assert:Equals(iLenRuns, integer(oOut:Size)).
        Assert:Equals(cMd5Runs, Bytes:Md5Hex(oOut)).
    end method.

    /* ---- gzip container ---- */

    @Test.
    method public void MultiMemberGzipIsConcatenated():
        Assert:Equals("hello world", oInf:Gunzip(Hex(cGzMulti)):AsCharacter()).
    end method.

    @Test.
    method public void ZeroPaddingAfterTheLastMemberIsIgnored():
        Assert:Equals("hello ", oInf:Gunzip(Hex(cGzPad)):AsCharacter()).
    end method.

    @Test.
    method public void EmptyGzipMemberGivesAnEmptyBody():
        Assert:Equals(0, integer(oInf:Gunzip(Hex(cGzEmpty)):Size)).
    end method.

    @Test.
    method public void HeaderWithFileNameIsSkipped():
        Assert:Equals("hello hello hello hello hello", oInf:Gunzip(Hex(cGzNamed)):AsCharacter()).
    end method.

    /* ---- corrupt and truncated data ---- */

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void BadMagicIsRejected():
        oInf:Gunzip(Hex(cBadMagic)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void CorruptStreamIsRejected():
        oInf:Gunzip(Hex(cGzCorrupt)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void TruncatedStreamIsRejected():
        oInf:Gunzip(Hex(cGzTrunc)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void WrongCrcIsRejected():
        oInf:Gunzip(Hex(cGzBadCrc)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void WrongIsizeIsRejected():
        oInf:Gunzip(Hex(cGzBadSize)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void WrongAdlerIsRejected():
        oInf:Zlib(Hex(cZlBadAdler)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void GzipDataIsNotZlib():
        oInf:Zlib(Hex(cGzHello)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void EmptyInputIsRejected():
        oInf:Gunzip(new ByteBuffer()).
    end method.

    /* ---- checksum policy ---- */

    @Test.
    method public void ChecksumCanBeSwitchedOff():
        oInf:VerifyChecksum = false.
        Assert:Equals("hello hello hello hello hello", oInf:Gunzip(Hex(cGzBadCrc)):AsCharacter()).
        oInf:VerifyChecksum = true.
    end method.

    @Test.
    method public void ChecksumIsSkippedBeyondTheLimitButTheLengthIsStillChecked():
        define variable lThrown as logical no-undo.
        oInf:ChecksumLimit = 10.
        Assert:Equals("hello hello hello hello hello", oInf:Gunzip(Hex(cGzBadCrc)):AsCharacter()).
        do on error undo, leave:
            oInf:Gunzip(Hex(cGzBadSize)).
            catch e as Gallop.Http.Errors.DecompressionError:
                lThrown = true.
            end catch.
        end.
        oInf:ChecksumLimit = 262144.
        Assert:IsTrue(lThrown).
    end method.

    /* ---- decompression bombs ---- */

    @Test(expected="Gallop.Http.Errors.DecodedSizeLimitError").
    method public void OutputBeyondMaxOutputIsRefused():
        oInf:MaxOutput = 10.
        oInf:Gunzip(Hex(cGzHello)).
    end method.

    @Test.
    method public void TheLimitErrorIsADecompressionError():
        define variable lIsBase as logical no-undo.
        oInf:MaxOutput = 100.
        do on error undo, leave:
            oInf:Gunzip(Hex(cGzRuns)).
            catch e as Gallop.Http.Errors.DecompressionError:
                lIsBase = e:GetClass():TypeName = "Gallop.Http.Errors.DecodedSizeLimitError".
            end catch.
        end.
        oInf:MaxOutput = 536870912.
        Assert:IsTrue(lIsBase).
    end method.

end class.
