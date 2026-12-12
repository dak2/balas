i = 0
n = 0
while i < 5
  i += 1
  case i % 2
  when 0
    next
  else
    n += 1
  end
end
puts(n == 3 ? "ok" : "ng")
