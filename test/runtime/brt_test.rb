# brt の単体テスト（設計書 10.2「注意する意味」の境界値）。
# 期待値は Lean 4 の #eval の結果。CRuby で実行する:
#   ruby test/runtime/brt_test.rb
require "minitest/autorun"
load File.expand_path("../../Balas/Runtime/brt.rb", __dir__)

# brt_apply のテスト用ディスパッチャ（本来は生成コードが作る）
def __call(fid, args)
  case fid
  when 0 then args[0] + args[1]            # add : Nat → Nat → Nat
  when 1 then [:pap, 0, 2, [args[0] * 10]] # 1 引数で関数を返す
  when 2 then $hook_log << args[0]; 0      # panic フック
  else raise "unknown fid #{fid}"
  end
end

class BrtTest < Minitest::Test
  MAX = BRT_INT_MAX
  MIN = BRT_INT_MIN

  def setup
    $brt_panic_hook = nil
    $brt_panic_continue = 0
  end

  def assert_panics(&blk)
    e = assert_raises(RuntimeError, &blk)
    assert_match(/\Abalas panic: /, e.message)
  end

  def test_int_max_is_64bit
    assert_equal 2**63 - 1, MAX
    assert_equal(-2**63, MIN)
  end

  # ---- panic ----

  def test_panic_raises_by_default
    assert_panics { brt_panic("x") }
  end

  def test_panic_hook_called_before_raise
    log = []
    $brt_panic_hook = ->(m) { log << m }
    assert_panics { brt_panic("boom") }
    assert_equal ["boom"], log
  end

  def test_panic_hook_may_be_a_pap
    $hook_log = []
    $brt_panic_hook = [:pap, 2, 1, []]
    assert_panics { brt_panic("boom") }
    assert_equal ["boom"], $hook_log
  end

  def test_panic_continue_returns_default
    $brt_panic_continue = 1
    assert_equal 42, brt_panic_fn(42, "x")
    assert_equal 0, brt_nat_add(MAX, 1)
  end

  # ---- tag / bool ----

  def test_tag
    assert_equal 3, brt_tag(3)
    assert_equal 1, brt_tag([1, 10, 20])
  end

  def test_bool
    assert_equal 1, brt_bool(true)
    assert_equal 0, brt_bool(false)
  end

  # ---- Nat ----

  def test_nat_add
    assert_equal 5, brt_nat_add(2, 3)
    assert_equal MAX, brt_nat_add(MAX - 1, 1)
    assert_panics { brt_nat_add(MAX, 1) }
  end

  def test_nat_sub_truncates_at_zero
    assert_equal 0, brt_nat_sub(3, 5)   # #eval (3 - 5 : Nat) = 0
    assert_equal 2, brt_nat_sub(5, 3)
    assert_equal 0, brt_nat_sub(0, 0)
  end

  def test_nat_mul
    assert_equal 12, brt_nat_mul(3, 4)
    assert_equal 0, brt_nat_mul(0, MAX)
    assert_equal 0, brt_nat_mul(MAX, 0)
    assert_equal MAX, brt_nat_mul(MAX, 1)
    assert_panics { brt_nat_mul(2**32, 2**31) }
    assert_panics { brt_nat_mul(MAX, 2) }
  end

  def test_nat_div_mod_by_zero
    assert_equal 0, brt_nat_div(7, 0)   # #eval 7 / 0 = 0
    assert_equal 7, brt_nat_mod(7, 0)   # #eval 7 % 0 = 7
    assert_equal 2, brt_nat_div(7, 3)
    assert_equal 1, brt_nat_mod(7, 3)
  end

  def test_nat_pred
    assert_equal 0, brt_nat_pred(0)
    assert_equal 4, brt_nat_pred(5)
  end

  def test_nat_compare
    assert_equal 1, brt_nat_dec_eq(3, 3)
    assert_equal 0, brt_nat_dec_eq(3, 4)
    assert_equal 1, brt_nat_dec_lt(3, 4)
    assert_equal 0, brt_nat_dec_lt(4, 4)
    assert_equal 1, brt_nat_dec_le(4, 4)
    assert_equal 0, brt_nat_dec_le(5, 4)
  end

  def test_nat_bitwise
    assert_equal 0b1000, brt_nat_land(0b1100, 0b1010)
    assert_equal 0b1110, brt_nat_lor(0b1100, 0b1010)
    assert_equal 0b0110, brt_nat_xor(0b1100, 0b1010)
  end

  def test_nat_shift
    assert_equal 8, brt_nat_shiftl(1, 3)
    assert_equal 0, brt_nat_shiftl(0, 1000)
    assert_equal 2**62, brt_nat_shiftl(1, 62)
    assert_panics { brt_nat_shiftl(1, 63) }
    assert_panics { brt_nat_shiftl(3, 62) }
    assert_equal 1, brt_nat_shiftr(8, 3)
    assert_equal 0, brt_nat_shiftr(MAX, 63)
    assert_equal 0, brt_nat_shiftr(MAX, 1000)
  end

  # ---- Int ----

  def test_int_add_sub
    assert_equal(-1, brt_int_add(2, -3))
    assert_equal MAX, brt_int_add(MAX - 1, 1)
    assert_equal MIN, brt_int_add(MIN + 1, -1)
    assert_panics { brt_int_add(MAX, 1) }
    assert_panics { brt_int_add(MIN, -1) }
    assert_equal 5, brt_int_sub(2, -3)
    assert_panics { brt_int_sub(MIN, 1) }
    assert_panics { brt_int_sub(MAX, -1) }
    assert_equal MIN, brt_int_sub(-1, MAX)
  end

  def test_int_mul
    assert_equal(-12, brt_int_mul(3, -4))
    assert_equal 12, brt_int_mul(-3, -4)
    assert_equal 0, brt_int_mul(MIN, 0)
    assert_equal(-MAX, brt_int_mul(MAX, -1))
    assert_panics { brt_int_mul(MAX, 2) }
    assert_panics { brt_int_mul(MIN, -1) }
    assert_panics { brt_int_mul(-(2**32), 2**32) }
  end

  def test_int_neg_and_conversions
    assert_equal(-5, brt_int_neg(5))
    assert_equal MIN + 1, brt_int_neg(MAX)
    assert_panics { brt_int_neg(MIN) }
    assert_equal 5, brt_int_of_nat(5)
    assert_equal 0, brt_int_to_nat(-5)   # #eval (-5 : Int).toNat = 0
    assert_equal 5, brt_int_to_nat(5)
  end

  def test_int_compare
    assert_equal 1, brt_int_dec_lt(-1, 0)
    assert_equal 1, brt_int_dec_le(-1, -1)
    assert_equal 0, brt_int_dec_eq(-1, 1)
  end

  # ---- 固定幅 ----

  def test_udiv_umod_by_zero
    assert_equal 0, brt_udiv(200, 0)    # #eval (200 : UInt8) / 0 = 0
    assert_equal 200, brt_umod(200, 0)  # #eval (200 : UInt8) % 0 = 200
    assert_equal 66, brt_udiv(200, 3)
    assert_equal 2, brt_umod(200, 3)
  end

  def test_u32_mul_wraps
    assert_equal (0xFFFFFFFF * 0xFFFFFFFF) & 0xFFFFFFFF, brt_u32_mul(0xFFFFFFFF, 0xFFFFFFFF)
    assert_equal (123456789 * 987654321) & 0xFFFFFFFF, brt_u32_mul(123456789, 987654321)
    assert_equal 0, brt_u32_mul(0x10000, 0x10000)
  end

  def test_u64
    assert_equal 5, brt_u64_add(2, 3)
    assert_panics { brt_u64_add(MAX, 1) }      # 2^63 は v1 では表せない
    assert_panics { brt_u64_sub(0, 1) }        # Lean では 2^64 - 1
    assert_equal 0, brt_u64_sub(3, 3)
    assert_panics { brt_u64_mul(2**32, 2**31) }
    assert_equal 8, brt_u64_shiftl(1, 3)
    assert_equal 8, brt_u64_shiftl(1, 67)      # シフト量は mod 64
    assert_equal 1, brt_u64_shiftr(8, 67)
  end

  # ---- Char ----

  def test_char_of_nat
    assert_equal 65, brt_char_of_nat(65)
    assert_equal 0, brt_char_of_nat(0xD800)
    assert_equal 0, brt_char_of_nat(0xDFFF)
    assert_equal 0xE000, brt_char_of_nat(0xE000)
    assert_equal 0x10FFFF, brt_char_of_nat(0x10FFFF)
    assert_equal 0, brt_char_of_nat(0x110000)
  end

  # ---- String ----

  def test_str_append_and_repr
    assert_equal "ab", brt_str_append("a", "b")
    assert_equal "123", brt_nat_repr(123)
    assert_equal "0", brt_nat_repr(0)
    assert_equal "2432902008176640000", brt_nat_repr(2432902008176640000)
    assert_equal MAX.to_s, brt_nat_repr(MAX)
  end

  def test_utf8_encoding
    assert_equal "A".bytes, brt_utf8(0x41).bytes
    assert_equal "é".bytes, brt_utf8(0xE9).bytes
    assert_equal "あ".bytes, brt_utf8(0x3042).bytes
    assert_equal "😀".bytes, brt_utf8(0x1F600).bytes
    assert_equal "ab".bytes, brt_str_push("a", 0x62).bytes
  end

  def test_str_length_counts_chars
    assert_equal 0, brt_str_length("")
    assert_equal 3, brt_str_length("abc")
    assert_equal 3, brt_str_length("aあ😀")   # #eval "aあ😀".length = 3
  end

  def test_str_dec_eq
    assert_equal 1, brt_str_dec_eq("a", "a")
    assert_equal 0, brt_str_dec_eq("a", "b")
  end

  # ---- Array ----

  def test_array_is_copy_on_write
    a = brt_array_mk_empty(0)
    b = brt_array_push(a, 1)
    assert_equal [], a
    assert_equal [1], b
    c = brt_array_set(b, 0, 9)
    assert_equal [1], b
    assert_equal [9], c
    assert_equal 1, brt_array_size(c)
    assert_equal 9, brt_array_get(c, 0)
  end

  def test_array_bang_ops
    a = [10, 20]
    assert_equal 20, brt_array_get_bang(0, a, 1)
    assert_equal [10, 5], brt_array_set_bang(a, 1, 5)
    assert_equal [10, 20], a
    assert_panics { brt_array_get_bang(0, a, 2) }
    assert_panics { brt_array_set_bang(a, 2, 5) }
    $brt_panic_continue = 1
    assert_equal 7, brt_array_get_bang(7, a, 2)        # 既定値を返す
    assert_equal [10, 20], brt_array_set_bang(a, 2, 5) # 元の配列を返す
  end

  # ---- クロージャ ----

  def test_apply_partial_exact_and_over
    add = [:pap, 0, 2, []]
    add1 = brt_apply(add, [1])
    assert_equal [:pap, 0, 2, [1]], add1
    assert_equal 3, brt_apply(add1, [2])
    assert_equal 3, brt_apply(add, [1, 2])
    mk = [:pap, 1, 1, []]
    assert_equal 25, brt_apply(mk, [2, 5])   # (mk 2) 5 = 20 + 5
  end

  def test_unreachable_panics
    assert_panics { brt_unreachable }
  end
end
