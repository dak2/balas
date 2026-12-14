# brt の単体テスト（設計書 10.2「注意する意味」の境界値）。期待値は Lean 4 の #eval の結果。
# CRuby と FemtoRuby の両方で動くよう、minitest もラムダも使わない。brt.rb の後ろに連結して実行する:
#   cat Balas/Runtime/brt.rb test/runtime/brt_check.rb > /tmp/t.rb && ruby /tmp/t.rb

MAX = 9223372036854775807
MIN = -9223372036854775807 - 1

$passed = 0
$failed = 0

def check(name, actual, expected)
  if actual == expected
    $passed += 1
  else
    $failed += 1
    puts "FAIL #{name}: expected #{expected.inspect}, got #{actual.inspect}"
  end
end

def check_panics(name)
  $brt_panic_continue = 0
  ok = false
  begin
    yield
  rescue => e
    ok = e.message.start_with?("balas panic: ")
  end
  if ok
    $passed += 1
  else
    $failed += 1
    puts "FAIL #{name}: expected a panic"
  end
end

def bytes_of(s)
  out = []
  i = 0
  while i < s.bytesize
    out.push(s.getbyte(i))
    i += 1
  end
  out
end

# brt_apply 用のディスパッチャ（本来は生成コードが作る）
$hook_log = []
def __call(fid, args)
  case fid
  when 0
    return args[0] + args[1]
  when 1
    return [:pap, 0, 2, [args[0] * 10]]
  when 2
    $hook_log.push(args[0])
    return 0
  end
  raise "unknown fid"
end

# ---- panic ----
check_panics("panic raises") { brt_panic("x") }
$brt_panic_hook = [:pap, 2, 1, []]
check_panics("panic hook") { brt_panic("boom") }
check("panic hook called", $hook_log, ["boom"])
$brt_panic_hook = nil
$brt_panic_continue = 1
check("panic continue", brt_panic_fn(42, "x"), 42)
check("nat add overflow continue", brt_nat_add(MAX, 1), 0)
$brt_panic_continue = 0

# ---- tag / bool ----
check("tag int", brt_tag(3), 3)
check("tag array", brt_tag([1, 10, 20]), 1)
check("bool t", brt_bool(true), 1)
check("bool f", brt_bool(false), 0)

# ---- Nat ----
check("nat add", brt_nat_add(2, 3), 5)
check("nat add max", brt_nat_add(MAX - 1, 1), MAX)
check_panics("nat add overflow") { brt_nat_add(MAX, 1) }
check("nat sub trunc", brt_nat_sub(3, 5), 0)
check("nat sub", brt_nat_sub(5, 3), 2)
check("nat mul", brt_nat_mul(3, 4), 12)
check("nat mul 0", brt_nat_mul(0, MAX), 0)
check("nat mul max", brt_nat_mul(MAX, 1), MAX)
check_panics("nat mul overflow") { brt_nat_mul(4294967296, 2147483648) }
check_panics("nat mul overflow 2") { brt_nat_mul(MAX, 2) }
check("nat div 0", brt_nat_div(7, 0), 0)
check("nat mod 0", brt_nat_mod(7, 0), 7)
check("nat div", brt_nat_div(7, 3), 2)
check("nat mod", brt_nat_mod(7, 3), 1)
check("nat pred 0", brt_nat_pred(0), 0)
check("nat dec_eq", brt_nat_dec_eq(3, 3), 1)
check("nat dec_lt", brt_nat_dec_lt(4, 4), 0)
check("nat dec_le", brt_nat_dec_le(4, 4), 1)
check("nat land", brt_nat_land(12, 10), 8)
check("nat lor", brt_nat_lor(12, 10), 14)
check("nat xor", brt_nat_xor(12, 10), 6)
check("nat shl", brt_nat_shiftl(1, 3), 8)
check("nat shl 0", brt_nat_shiftl(0, 1000), 0)
check("nat shl 62", brt_nat_shiftl(1, 62), 4611686018427387904)
check_panics("nat shl 63") { brt_nat_shiftl(1, 63) }
check_panics("nat shl over") { brt_nat_shiftl(3, 62) }
check("nat shr", brt_nat_shiftr(8, 3), 1)
check("nat shr big", brt_nat_shiftr(MAX, 1000), 0)

# ---- Int ----
check("int add", brt_int_add(2, -3), -1)
check("int add min", brt_int_add(MIN + 1, -1), MIN)
check_panics("int add over") { brt_int_add(MAX, 1) }
check_panics("int add under") { brt_int_add(MIN, -1) }
check("int sub", brt_int_sub(2, -3), 5)
check("int sub min", brt_int_sub(-1, MAX), MIN)
check_panics("int sub under") { brt_int_sub(MIN, 1) }
check_panics("int sub over") { brt_int_sub(MAX, -1) }
check("int mul", brt_int_mul(3, -4), -12)
check("int mul neg", brt_int_mul(-3, -4), 12)
check("int mul max neg", brt_int_mul(MAX, -1), -MAX)
check_panics("int mul over") { brt_int_mul(MAX, 2) }
check_panics("int mul min") { brt_int_mul(MIN, -1) }
check("int neg", brt_int_neg(5), -5)
check_panics("int neg min") { brt_int_neg(MIN) }
check("int to_nat neg", brt_int_to_nat(-5), 0)
check("int dec_lt", brt_int_dec_lt(-1, 0), 1)
check("int nat_abs", brt_int_nat_abs(-5), 5)
check_panics("int nat_abs min") { brt_int_nat_abs(MIN) }

# ---- 固定幅 ----
check("udiv 0", brt_udiv(200, 0), 0)
check("umod 0", brt_umod(200, 0), 200)
check("u32 mul wrap", brt_u32_mul(4294967295, 4294967295), 1)
check("u32 mul", brt_u32_mul(123456789, 987654321), 4227814277)
check("u32 mul 2^32", brt_u32_mul(65536, 65536), 0)
check("u64 add", brt_u64_add(2, 3), 5)
check_panics("u64 add over") { brt_u64_add(MAX, 1) }
check_panics("u64 sub under") { brt_u64_sub(0, 1) }
check("u64 shl mod", brt_u64_shiftl(1, 67), 8)
check("u64 shr mod", brt_u64_shiftr(8, 67), 1)

# ---- Char ----
check("char ok", brt_char_of_nat(65), 65)
check("char surrogate", brt_char_of_nat(55296), 0)
check("char max", brt_char_of_nat(1114111), 1114111)
check("char over", brt_char_of_nat(1114112), 0)

# ---- String ----
check("str append", brt_str_append("a", "b"), "ab")
check("nat repr 0", brt_nat_repr(0), "0")
check("nat repr big", brt_nat_repr(2432902008176640000), "2432902008176640000")
check("nat repr max", brt_nat_repr(MAX), "9223372036854775807")
check("utf8 1", bytes_of(brt_utf8(65)), [65])
check("utf8 2", bytes_of(brt_utf8(233)), [195, 169])
check("utf8 3", bytes_of(brt_utf8(12354)), [227, 129, 130])
check("utf8 4", bytes_of(brt_utf8(128512)), [240, 159, 152, 128])
check("str push", bytes_of(brt_str_push("a", 98)), [97, 98])
check("str length", brt_str_length("a" + brt_utf8(12354) + brt_utf8(128512)), 3)
check("str dec_eq", brt_str_dec_eq("a", "b"), 0)
check("str push utf8", brt_str_push("\u3042", 12354), "\u3042\u3042")

# ---- Array ----
a = brt_array_mk_empty(0)
b = brt_array_push(a, 1)
check("array cow push", a, [])
check("array push", b, [1])
c = brt_array_set(b, 0, 9)
check("array cow set", b, [1])
check("array set", c, [9])
check("array get!", brt_array_get_bang(0, [10, 20], 1), 20)
check("array set!", brt_array_set_bang([10, 20], 1, 5), [10, 5])
check_panics("array get! oob") { brt_array_get_bang(0, [10, 20], 2) }
$brt_panic_continue = 1
check("array get! oob default", brt_array_get_bang(7, [10, 20], 2), 7)
check("array set! oob", brt_array_set_bang([10, 20], 2, 5), [10, 20])
$brt_panic_continue = 0

# ---- クロージャ ----
add = [:pap, 0, 2, []]
add1 = brt_apply(add, [1])
check("apply partial", add1, [:pap, 0, 2, [1]])
check("apply exact", brt_apply(add1, [2]), 3)
check("apply all", brt_apply(add, [1, 2]), 3)
check("apply over", brt_apply([:pap, 1, 1, []], [2, 5]), 25)

check_panics("unreachable") { brt_unreachable }

puts "brt: #{$passed} passed, #{$failed} failed"
if $failed > 0
  raise "brt tests failed"
end
