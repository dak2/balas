/-! 文字列まわりの小さな道具。Lean の String API は版ごとに変わりやすいので、
`List Char` を経由する素朴な実装に寄せている。 -/

namespace Balas

def isIdentChar (c : Char) : Bool := c.isAlphanum || c == '_'

/-- `s` の中で `pre` で始まる識別子をすべて返す（重複あり、出現順） -/
def identsWithPrefix (pre : String) (s : String) : List String :=
  let rec go (cs : List Char) (cur : List Char) (acc : List String) : List String :=
    match cs with
    | [] => finish cur acc
    | c :: rest =>
      if isIdentChar c then go rest (c :: cur) acc
      else go rest [] (finish cur acc)
  go s.toList [] [] |>.reverse
where
  finish (cur : List Char) (acc : List String) : List String :=
    if cur.isEmpty then acc
    else
      let w := String.ofList cur.reverse
      if w.startsWith pre then w :: acc else acc

def indentStr (n : Nat) : String := String.ofList (List.replicate (2 * n) ' ')

/-- `TrafficLight` → `TRAFFIC_LIGHT`、`red` → `RED` -/
def upperSnake (s : String) : String :=
  let rec go (cs : List Char) (prevLower : Bool) (acc : List Char) : List Char :=
    match cs with
    | [] => acc
    | c :: rest =>
      let acc := if c.isUpper && prevLower then '_' :: acc else acc
      let c' := if isIdentChar c then c.toUpper else '_'
      go rest (c.isLower || c.isDigit) (c' :: acc)
  String.ofList (go s.toList false []).reverse

def hex2 (n : Nat) : String :=
  let d (k : Nat) : Char := if k < 10 then Char.ofNat (48 + k) else Char.ofNat (55 + k)
  String.ofList [d ((n / 16) % 16), d (n % 16)]

/-- Ruby のダブルクォート文字列リテラル -/
def rubyStr (s : String) : String :=
  let esc (c : Char) : String :=
    if c == '"' then "\\\""
    else if c == '\\' then "\\\\"
    else if c == '#' then "\\#"
    else if c == '\n' then "\\n"
    else if c.toNat < 0x20 || c.toNat == 0x7f then "\\x" ++ hex2 c.toNat
    else c.toString
  "\"" ++ String.join (s.toList.map esc) ++ "\""

end Balas
