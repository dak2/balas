a = [1, 2]
b = a.dup
b[0] = 9
puts(a[0] == 1 && b[0] == 9 ? "ok" : "ng")
