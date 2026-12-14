# Balas Runtime (brt)
#
# Lean の @[extern] を Ruby で実装したランタイム。生成コードの先頭に、使う関数だけが
# 切り出されて埋め込まれる（Balas.Runtime）。切り出しは次の規約に依存する:
#   - 各関数は行頭の `def brt_...` で始まり、行頭の `end` で終わる
#   - 定数とグローバル変数の初期化は `# @brt-prelude` と `# @brt-prelude-end` の間に置く
#   - 関数どうしの依存は本文中の `brt_` で始まる識別子から求める
#
# PicoRuby (mruby/c) で動くよう、制御構文は while / case / if、トップレベル def、
# グローバル変数だけを使う。三項演算子と後置 if は Q-2 の確認が済むまで使わない。
#
# 値表現（設計書 第 8 章）:
#   Bool は Integer 0 / 1、フィールドなしのコンストラクタは Integer（タグ）、
#   フィールドありは Array [tag, fields...]、クロージャは [:pap, fid, arity, args]。

# @brt-prelude
BRT_INT_MAX = 9223372036854775807
BRT_INT_MIN = -9223372036854775807 - 1
$brt_panic_hook = nil
$brt_panic_continue = 0
# @brt-prelude-end

# ---- panic ---------------------------------------------------------------

# 証明の前提が崩れた合図。既定は例外。$brt_panic_hook があれば先に呼ぶ。
# $brt_panic_continue == 1（--panic=continue）のときは例外を投げずに戻る。
def brt_panic(msg)
  h = $brt_panic_hook
  if h != nil
    if h.is_a?(Array)
      brt_apply(h, [msg])
    else
      h.call(msg)
    end
  end
  if $brt_panic_continue != 1
    raise "balas panic: " + msg
  end
  0
end

# Lean の panicCore（lean_panic_fn）。既定値 d を返す。
def brt_panic_fn(d, msg)
  brt_panic(msg)
  d
end

def brt_unreachable
  brt_panic("unreachable code has been reached")
end

# ---- オブジェクト ----------------------------------------------------------

# EmitC の lean_obj_tag 相当
def brt_tag(x)
  if x.is_a?(Integer)
    return x
  end
  x[0]
end

# ---- Bool ----------------------------------------------------------------

def brt_bool(c)
  if c
    return 1
  end
  0
end

# ---- Nat（0 以上 BRT_INT_MAX 以下。超えたら panic）------------------------

def brt_nat_add(a, b)
  if a > BRT_INT_MAX - b
    return brt_panic_fn(0, "Nat overflow")
  end
  a + b
end

# Lean の Nat.sub は 0 で打ち止め
def brt_nat_sub(a, b)
  if a < b
    return 0
  end
  a - b
end

def brt_nat_mul(a, b)
  if a != 0
    if b > BRT_INT_MAX / a
      return brt_panic_fn(0, "Nat overflow")
    end
  end
  a * b
end

# n / 0 = 0
def brt_nat_div(a, b)
  if b == 0
    return 0
  end
  a / b
end

# n % 0 = n
def brt_nat_mod(a, b)
  if b == 0
    return a
  end
  a % b
end

def brt_nat_pred(a)
  if a == 0
    return 0
  end
  a - 1
end

def brt_nat_dec_eq(a, b)
  if a == b
    return 1
  end
  0
end

def brt_nat_dec_lt(a, b)
  if a < b
    return 1
  end
  0
end

def brt_nat_dec_le(a, b)
  if a <= b
    return 1
  end
  0
end

def brt_nat_land(a, b)
  a & b
end

def brt_nat_lor(a, b)
  a | b
end

def brt_nat_xor(a, b)
  a ^ b
end

def brt_nat_shiftl(a, b)
  if a == 0
    return 0
  end
  if b >= 63
    return brt_panic_fn(0, "Nat overflow")
  end
  if a > (BRT_INT_MAX >> b)
    return brt_panic_fn(0, "Nat overflow")
  end
  a << b
end

def brt_nat_shiftr(a, b)
  if b >= 63
    return 0
  end
  a >> b
end

# ---- Int（BRT_INT_MIN 以上 BRT_INT_MAX 以下。超えたら panic）--------------

def brt_int_add(a, b)
  if b > 0
    if a > BRT_INT_MAX - b
      return brt_panic_fn(0, "Int overflow")
    end
  else
    if a < BRT_INT_MIN - b
      return brt_panic_fn(0, "Int overflow")
    end
  end
  a + b
end

def brt_int_sub(a, b)
  if b < 0
    if a > BRT_INT_MAX + b
      return brt_panic_fn(0, "Int overflow")
    end
  else
    if a < BRT_INT_MIN + b
      return brt_panic_fn(0, "Int overflow")
    end
  end
  a - b
end

# 積がちょうど BRT_INT_MIN になる場合も保守的に panic する（v1 の制限）
def brt_int_mul(a, b)
  if a == 0
    return 0
  end
  if b == 0
    return 0
  end
  if a == BRT_INT_MIN
    return brt_panic_fn(0, "Int overflow")
  end
  if b == BRT_INT_MIN
    return brt_panic_fn(0, "Int overflow")
  end
  na = a
  if na < 0
    na = -na
  end
  nb = b
  if nb < 0
    nb = -nb
  end
  if nb > BRT_INT_MAX / na
    return brt_panic_fn(0, "Int overflow")
  end
  a * b
end

def brt_int_neg(a)
  if a == BRT_INT_MIN
    return brt_panic_fn(0, "Int overflow")
  end
  -a
end

def brt_int_of_nat(n)
  n
end

def brt_int_to_nat(a)
  if a < 0
    return 0
  end
  a
end

def brt_int_nat_abs(a)
  if a < 0
    if a == BRT_INT_MIN
      return brt_panic_fn(0, "Int overflow")
    end
    return -a
  end
  a
end

def brt_int_dec_eq(a, b)
  if a == b
    return 1
  end
  0
end

def brt_int_dec_lt(a, b)
  if a < b
    return 1
  end
  0
end

def brt_int_dec_le(a, b)
  if a <= b
    return 1
  end
  0
end

# ---- 固定幅整数の共通部分 --------------------------------------------------

# UInt8〜UInt32 の x / 0 = 0（四則演算そのものは生成コードにインライン展開する）
def brt_udiv(a, b)
  if b == 0
    return 0
  end
  a / b
end

# x % 0 = x
def brt_umod(a, b)
  if b == 0
    return a
  end
  a % b
end

# UInt32 の積。64bit の VM でも桁あふれしないよう 16bit ずつ掛ける
def brt_u32_mul(a, b)
  lo = a * (b & 0xFFFF)
  hi = (a * (b >> 16)) & 0xFFFF
  (lo + (hi << 16)) & 0xFFFFFFFF
end

# ---- UInt64（v1 は 2^63 以上を表せないので panic。Q-3）---------------------

def brt_u64_add(a, b)
  if a > BRT_INT_MAX - b
    return brt_panic_fn(0, "UInt64 value out of v1 range")
  end
  a + b
end

def brt_u64_sub(a, b)
  if a < b
    return brt_panic_fn(0, "UInt64 value out of v1 range")
  end
  a - b
end

def brt_u64_mul(a, b)
  if a != 0
    if b > BRT_INT_MAX / a
      return brt_panic_fn(0, "UInt64 value out of v1 range")
    end
  end
  a * b
end

def brt_u64_shiftl(a, b)
  s = b % 64
  if a == 0
    return 0
  end
  if s >= 63
    return brt_panic_fn(0, "UInt64 value out of v1 range")
  end
  if a > (BRT_INT_MAX >> s)
    return brt_panic_fn(0, "UInt64 value out of v1 range")
  end
  a << s
end

def brt_u64_shiftr(a, b)
  s = b % 64
  if s >= 63
    return 0
  end
  a >> s
end

# Nat → UInt64 は 2^64 で剰余。Nat は BRT_INT_MAX 以下なのでそのまま
def brt_u64_of_nat(n)
  n
end

# ---- Char ----------------------------------------------------------------

# サロゲート範囲と 0x10FFFF 超は 0 に置き換える（Lean の Char.ofNat）
def brt_char_of_nat(n)
  if n > 0x10FFFF
    return 0
  end
  if n >= 0xD800
    if n <= 0xDFFF
      return 0
    end
  end
  n
end

# ---- String（UTF-8 バイト列）----------------------------------------------

def brt_str_append(a, b)
  a + b
end

# コードポイントを UTF-8 のバイト列にする
def brt_utf8(c)
  if c < 0x80
    return c.chr
  end
  s = ""
  if c < 0x800
    s = (0xC0 | (c >> 6)).chr + (0x80 | (c & 0x3F)).chr
  else
    if c < 0x10000
      s = (0xE0 | (c >> 12)).chr + (0x80 | ((c >> 6) & 0x3F)).chr + (0x80 | (c & 0x3F)).chr
    else
      s = (0xF0 | (c >> 18)).chr + (0x80 | ((c >> 12) & 0x3F)).chr + (0x80 | ((c >> 6) & 0x3F)).chr + (0x80 | (c & 0x3F)).chr
    end
  end
  brt_utf8_tag(s)
end

# CRuby では Integer#chr がバイナリ文字列になるので UTF-8 に付け替える。
# FemtoRuby に force_encoding はないが、文字列は常にバイト列なので何もしなくてよい
def brt_utf8_tag(s)
  begin
    s.force_encoding("UTF-8")
  rescue
  end
  s
end

def brt_str_push(s, c)
  s + brt_utf8(c)
end

# 文字数（UTF-8 の継続バイト 10xxxxxx を数えない）
def brt_str_length(s)
  n = 0
  i = 0
  len = s.bytesize
  while i < len
    if (s.getbyte(i) & 0xC0) != 0x80
      n += 1
    end
    i += 1
  end
  n
end

def brt_str_dec_eq(a, b)
  if a == b
    return 1
  end
  0
end

# Integer#to_s を使わない。mruby/c（FemtoRuby）では 16 桁以上が切り詰められる
def brt_nat_repr(n)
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

# ---- Array（更新は常にコピー）---------------------------------------------

def brt_array_mk_empty(cap)
  []
end

def brt_array_push(a, x)
  b = a.dup
  b.push(x)
  b
end

def brt_array_size(a)
  a.size
end

# Array.get! : 範囲外は既定値 d を返して panic
def brt_array_get_bang(d, a, i)
  if i < a.size
    return a[i]
  end
  brt_panic_fn(d, "index out of bounds")
end

# Array.set! : 範囲外は配列をそのまま返して panic
def brt_array_set_bang(a, i, v)
  if i < a.size
    b = a.dup
    b[i] = v
    return b
  end
  brt_panic_fn(a, "index out of bounds")
end

# uget / fget: 添字は証明済みで範囲内
def brt_array_get(a, i)
  a[i]
end

# uset / fset
def brt_array_set(a, i, v)
  b = a.dup
  b[i] = v
  b
end

# ---- クロージャ ------------------------------------------------------------

# EmitC の lean_apply_n と同じ規則。__call は生成コード側のディスパッチャ。
def brt_apply(f, args)
  arity = f[2]
  all = f[3] + args
  if all.size < arity
    return [:pap, f[1], arity, all]
  end
  if all.size == arity
    return __call(f[1], all)
  end
  brt_apply(__call(f[1], all[0, arity]), all[arity, all.size - arity])
end

# ---- デバッグ --------------------------------------------------------------

# dbgTrace msg k : msg を出力して k () を返す
def brt_dbg_trace(msg, k)
  puts msg
  brt_apply(k, [0])
end
