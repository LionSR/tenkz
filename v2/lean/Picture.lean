import FTQCLean.Machine.Schedule

/-!
# Circuits of FTQCLean as pictures

`Picture.circuit C` is the text of a `\gates` of tenkz2 for a circuit `C` of the library.  Lean
evaluates the same `C` that its theorems are about, so the picture cannot differ from it by a slip
of the pen.  `tn to lean` is the way back: it writes the circuit of a picture for Lean, and
`tests/lean.sh` goes there and back again.
-/

namespace Picture

/-- The qubits from top to bottom, with the name of each as a formula, and options of its wire. -/
class Wires (Q : Type) where
  all : List Q
  name : Q → String
  options : Q → Option String := fun _ => none

instance {n : ℕ} : Wires (Fin n) := ⟨List.finRange n, fun i => toString i.val, fun _ => none⟩

section
variable {Q : Type} [W : Wires Q]

/-- One cell: what stands on the wire of a qubit. -/
def cell (text : String) (q : Q) : String := s!"{text}({W.name q})"

/-- The letters of a Pauli operator on their qubits, and its sign, which is `?` for `± i`. -/
def letters (P : Pauli Q) : String × List (Q × String) :=
  let l := W.all.filterMap fun q =>
    if P.x q = 1 then some (q, if P.z q = 1 then "Y" else "X")
    else if P.z q = 1 then some (q, "Z") else none
  let phase := (P.phase - ((l.filter (·.2 = "Y")).length : ZMod 4)).val
  (if phase = 0 then "" else if phase = 2 then "-" else "?", l)

/-- An operation, as cells side by side.  The factors of a Pauli gate are gates of their own; its
sign is a phase of the whole state, and is not drawn. -/
def ofGate : CliffordGate Q → List String
  | .H j => [cell "H" j]
  | .S j => [cell "S" j]
  | .CNOT c t _ => [cell "\\bullet" c ++ " " ++ cell "\\oplus" t]
  | .CZ a b _ => [cell "\\bullet" a ++ " " ++ cell "\\bullet" b]
  | .pauli P => (letters P).2.map fun (q, a) => cell a q

def ofInstr : CircuitInstr Q → List String
  | .gate g => ofGate g
  | .mpp P => match letters P with
    | ("", [(q, a)]) => [cell (if a = "Z" then "\\meter" else s!"M_{a}") q]
    | (sign, l) => [" ".intercalate (l.zipIdx.map fun ((q, a), k) =>
        cell s!"\{{if k = 0 then sign else ""}{a} : pauli}" q)]

/-- Operations one after the other, on lines of about a hundred characters. -/
def lines (ops : List String) : String :=
  let step := fun (st : String × ℕ) (op : String) =>
    if st.1 = "" then (op, op.length)
    else if st.2 + op.length > 100 then (st.1 ++ ";\n  " ++ op, op.length)
    else (st.1 ++ "; " ++ op, st.2 + op.length + 2)
  (ops.foldl step ("", 0)).1

def text (Q : Type) [W : Wires Q] (moments : List (List String)) : String :=
  let wire := fun q => match W.options q with
    | some o => s!"\{{W.name q} : {o}}"
    | none => W.name q
  s!"\\gates[wires=\{{", ".intercalate (W.all.map wire)}}]\{\n  " ++
    " \\\\\n  ".intercalate ((moments.filter (!·.isEmpty)).map lines) ++ " }"

/-- A circuit with its moments. -/
def circuit (C : MomentCircuit Q) : String := text Q (List.map (List.flatMap ofInstr) C)

/-- A circuit without moments. -/
def flat (C : List (CircuitInstr Q)) : String := text Q [List.flatMap ofInstr C]

end

end Picture
