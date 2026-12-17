using OpenEdge.Core.Assert.
using Gallop.Http.HeaderCollection.

block-level on error undo, throw.

class Gallop.Http.HeaderCollectionTest:

    @Test.
    method public void GetIsCaseInsensitive():
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        oHeaders:Set("Content-Type", "text/plain").
        Assert:Equals("text/plain", oHeaders:Get("content-type")).
        Assert:Equals("text/plain", oHeaders:Get("CONTENT-TYPE")).
    end method.

    @Test.
    method public void GetMissingReturnsUnknown():
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        Assert:IsNull(oHeaders:Get("X-Nope")).
        Assert:IsFalse(oHeaders:Has("X-Nope")).
    end method.

    @Test.
    method public void SetReplacesExistingValue():
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        oHeaders:Set("Accept", "a").
        oHeaders:Set("accept", "b").
        Assert:Equals("b", oHeaders:Get("Accept")).
        Assert:Equals(1, oHeaders:Count).
    end method.

    @Test.
    method public void AddKeepsDuplicatesAndGetJoinsThem():
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        oHeaders:Add("Set-Cookie", "a=1").
        oHeaders:Add("Set-Cookie", "b=2").
        Assert:Equals(2, oHeaders:Count).
        Assert:Equals("a=1, b=2", oHeaders:Get("Set-Cookie")).
    end method.

    @Test.
    method public void IndexedAccessPreservesInsertionOrderAndCase():
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        oHeaders:Add("Host", "example.com").
        oHeaders:Add("X-Custom", "1").
        Assert:Equals("Host", oHeaders:NameAt(1)).
        Assert:Equals("example.com", oHeaders:ValueAt(1)).
        Assert:Equals("X-Custom", oHeaders:NameAt(2)).
    end method.

    @Test.
    method public void RemoveDeletesAllValues():
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        oHeaders:Add("X-A", "1").
        oHeaders:Add("x-a", "2").
        oHeaders:Remove("X-A").
        Assert:IsFalse(oHeaders:Has("x-a")).
        Assert:Equals(0, oHeaders:Count).
    end method.

end class.
