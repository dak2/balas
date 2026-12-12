def f; return 1, 2; end
a, b = f
puts(a == 1 && b == 2 ? "ok" : "ng")
