a = [1, 2] + [3]
b = a[1, 2]
puts(a.size == 3 && b[0] == 2 && b.size == 2 ? "ok" : "ng")
