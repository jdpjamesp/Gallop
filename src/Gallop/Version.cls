/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The single place the library version is held. Keep in step with CHANGELOG.md. */
block-level on error undo, throw.

class Gallop.Version:

    define public static property Current as character no-undo initial "0.1.3"
        get.
        private set.

end class.
