s = "a" + 0xE3.chr + 0x81.chr + 0x82.chr
puts(s.bytesize == 4 ? "ok" : "ng")
