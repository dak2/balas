s = "aあ"
puts(s.bytesize == 4 && s.getbyte(1) == 0xE3 && s.byteslice(1, 3) == "あ" ? "ok" : "ng")
