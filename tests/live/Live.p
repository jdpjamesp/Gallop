/* Entry point for the live-API smoke run (needs internet; NOT part of build/test.sh).
   Usage: _progres -b -q -T <scratch> -p tests/live/Live.p -cpinternal utf-8 -cpstream utf-8
   Sets the propath first because LiveRun.p resolves its classes when it compiles. */
propath = "src," + propath.
run tests/live/LiveRun.p.
