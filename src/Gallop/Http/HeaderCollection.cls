/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Ordered, case-insensitive-by-name HTTP header collection. Duplicate names allowed via Add. */
block-level on error undo, throw.

class Gallop.Http.HeaderCollection:

    define private temp-table ttHeader no-undo
        field seq       as integer
        field name      as character case-sensitive
        field lowerName as character
        field val       as character
        index idxSeq is primary unique seq
        index idxName lowerName seq.

    define private variable iNextSeq as integer no-undo initial 1.

    define private variable iCount as integer no-undo.

    define public property Count as integer no-undo
        get():
            return iCount.
        end get.
        private set.

    method public void Add(pcName as character, pcValue as character):
        create ttHeader.
        assign ttHeader.seq       = iNextSeq
               ttHeader.name      = pcName
               ttHeader.lowerName = lc(pcName)
               ttHeader.val       = pcValue
               iNextSeq           = iNextSeq + 1
               iCount             = iCount + 1.
    end method.

    method public void Set(pcName as character, pcValue as character):
        this-object:Remove(pcName).
        this-object:Add(pcName, pcValue).
    end method.

    method public logical Has(pcName as character):
        return can-find(first ttHeader where ttHeader.lowerName = lc(pcName)).
    end method.

    /* All values for the name joined with ", " (RFC 9110 5.3); ? if absent. */
    method public character Get(pcName as character):
        define variable cResult as character no-undo.
        cResult = ?.
        define variable cLower as character no-undo.
        cLower = lc(pcName).
        for each ttHeader where ttHeader.lowerName = cLower by ttHeader.seq:
            cResult = (if cResult = ? then ttHeader.val else cResult + ", " + ttHeader.val).
        end.
        return cResult.
    end method.

    method public void Remove(pcName as character):
        define variable cLower as character no-undo.
        cLower = lc(pcName).
        for each ttHeader where ttHeader.lowerName = cLower:
            delete ttHeader.
            iCount = iCount - 1.
        end.
    end method.

    /* 1-based, in insertion order. Returns ? when out of range. */
    method public character NameAt(piIndex as integer):
        define variable iPos as integer no-undo.
        for each ttHeader by ttHeader.seq:
            iPos = iPos + 1.
            if iPos = piIndex then return ttHeader.name.
        end.
        return ?.
    end method.

    method public character ValueAt(piIndex as integer):
        define variable iPos as integer no-undo.
        for each ttHeader by ttHeader.seq:
            iPos = iPos + 1.
            if iPos = piIndex then return ttHeader.val.
        end.
        return ?.
    end method.

end class.
