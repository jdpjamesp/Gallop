/* Entry point for the client comparison. Sets the propath, then runs bench/BenchmarkRun.p (compiled after
   the propath is set, because it resolves classes). Run via: python bench/benchmark.py [sizes]. Always start _progres with -q (also for the stock client). */
propath = "src,tests," + propath + "," + (if os-getenv("DLC") <> ? then os-getenv("DLC") else "C:/Progress/OpenEdge") + (if opsys = "unix" then "/tty" else "/gui") + "/netlib/OpenEdge.Net.pl".
run bench/BenchmarkRun.p.
