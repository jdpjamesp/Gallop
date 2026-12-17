/* Entry point for the OS-level leak stress (run via bench/peak-memory.py).
   Sets the propath first because LeakStressRun.p resolves its classes when it compiles. */
propath = "src," + propath.
run bench/LeakStressRun.p.
