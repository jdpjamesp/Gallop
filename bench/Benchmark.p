/* Entry point for the client comparison. Sets the propath, then runs bench/BenchmarkRun.p (compiled after
   the propath is set, because it resolves classes). Run via: python bench/benchmark.py [sizes] */
propath = "src,tests," + propath + ",C:/Progress/OpenEdge/gui/netlib/OpenEdge.Net.pl".
run bench/BenchmarkRun.p.
