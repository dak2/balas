begin
  raise "boom"
rescue => e
  puts(e.message == "boom" ? "ok" : "ng")
end
