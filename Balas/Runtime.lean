import Balas.Util

/-!
# Balas.Runtime

ランタイム brt（`Runtime/brt.rb`）を埋め込み、生成コードが使う関数だけを切り出す。
切り出しの規約は brt.rb の先頭コメントを参照。
-/

namespace Balas.Runtime

def source : String := include_str "Runtime/brt.rb"

structure Fn where
  name : String
  /-- 直前のコメント行を含む関数のテキスト -/
  text : String
  deriving Inhabited

structure Parsed where
  prelude : String
  fns : Array Fn
  deriving Inhabited

def fnNameOf (line : String) : Option String :=
  if line.startsWith "def brt_" then
    let cs := (line.toList.drop 4).takeWhile isIdentChar
    some (String.ofList cs)
  else none

def parse (src : String) : Parsed := Id.run do
  let mut prelude : Array String := #[]
  let mut inPrelude := false
  let mut fns : Array Fn := #[]
  let mut comments : Array String := #[]
  let mut cur : Option (String × Array String) := none
  for line in src.splitOn "\n" do
    match cur with
    | some (name, ls) =>
      let ls := ls.push line
      if line == "end" then
        fns := fns.push { name, text := "\n".intercalate ls.toList }
        cur := none
      else
        cur := some (name, ls)
    | none =>
      if line == "# @brt-prelude" then inPrelude := true
      else if line == "# @brt-prelude-end" then inPrelude := false
      else if inPrelude then prelude := prelude.push line
      else
        match fnNameOf line with
        | some name =>
          cur := some (name, comments.push line)
          comments := #[]
        | none =>
          if line.startsWith "#" then comments := comments.push line
          else comments := #[]
  return { prelude := "\n".intercalate prelude.toList, fns }

def parsed : Parsed := parse source

def allNames : List String := parsed.fns.toList.map (·.name)

/-- `roots` から依存をたどって必要な関数を、brt.rb での出現順に返す -/
def select (roots : List String) : Array Fn := Id.run do
  let mut need : List String := []
  let mut todo := roots
  let mut fuel := 10000
  while fuel > 0 do
    fuel := fuel - 1
    match todo with
    | [] => break
    | n :: rest =>
      todo := rest
      if need.contains n then continue
      match parsed.fns.find? (·.name == n) with
      | none => pure ()
      | some f =>
        need := n :: need
        todo := identsWithPrefix "brt_" f.text ++ todo
  return parsed.fns.filter (fun f => need.contains f.name)

/-- 生成コード `code` が使う brt 関数を切り出して、プレリュードと合わせて返す -/
def render (code : String) (intMax : Option Nat := none) : String :=
  let fns := select (identsWithPrefix "brt_" code)
  let prelude := match intMax with
    | none => parsed.prelude
    | some m =>
      let ls := (parsed.prelude.splitOn "\n").map fun l =>
        if l.startsWith "BRT_INT_MAX = " then s!"BRT_INT_MAX = {m}"
        else if l.startsWith "BRT_INT_MIN = " then s!"BRT_INT_MIN = -{m} - 1"
        else l
      "\n".intercalate ls
  "\n\n".intercalate (prelude :: fns.toList.map (·.text))

end Balas.Runtime
