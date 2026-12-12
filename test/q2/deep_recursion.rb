def d(n)
  if n == 0
    return 0
  end
  1 + d(n - 1)
end
k = 10
while k <= 200
  d(k)
  puts "depth #{k}: ok"
  k += 10
end
