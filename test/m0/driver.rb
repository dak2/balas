# M0 の受け入れ確認: 生成コードの後ろに連結して実行する（Test/M0.lean と同じ出力になる）

# FemtoRuby の Integer#to_s は 16 桁以上を切り詰めるので、自前で 10 進にする
def dec(n)
  if n == 0
    return "0"
  end
  s = ""
  while n > 0
    s = (48 + n % 10).chr + s
    n = n / 10
  end
  s
end

ns = [0, 1, 5, 10, 20]
i = 0
while i < ns.size
  n = ns[i]
  puts "fact #{n} = " + dec(fact(n, 1))
  i += 1
end

s = traffic_init
i = 0
while i < 60
  tick = 1
  if i % 7 == 3
    tick = 0
  end
  r = traffic_step(s, tick)
  s = r[0]
  out = r[1]
  puts "step #{i}: #{out[1]} #{out[2]} #{traffic_t(s)}"
  i += 1
end
