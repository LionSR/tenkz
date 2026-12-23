import FTQCLean.Machine.Schedule
import FTQCLean.FT.CircuitMemory.Extraction

/-!
# Circuits of FTQCLean as pictures

`Picture.circuit C` is the text of a `\circuit` of tenkz2 for a circuit `C` of the library.  Lean
evaluates the same `C` that its theorems are about, so the picture cannot differ from it by a slip
of the pen.  `lake env lean Circuit.lean` in FTQCLean prints the pictures at the end of this file,
which are the samples in `samples/lean.txt`; `tests/lean.sh` compares the two.

A wire needs a place and a name, which `Fintype` does not give: see `Wires`.
-/

namespace Picture

/-- The qubits from top to bottom, each with the first cell of its wire. -/
class Wires (Q : Type) where
  all : List (Q × String)

instance {n : ℕ} : Wires (Fin n) := ⟨(List.finRange n).map fun i => (i, s!"{i.val} : qubit")⟩

/-- An operation: its cells, each on a wire given by its number, from top to bottom. -/
structure Op where
  cells : List (ℕ × String)
  /-- What is enough to write if nothing else stands in the column. -/
  alone : List (ℕ × String) := cells
  /-- It measures single qubits, so a wire may end here. -/
  ends : Bool := false

namespace Op

def wires (o : Op) : List ℕ := o.cells.map (·.1)
def top (o : Op) : ℕ := (o.wires.min?).getD 0
def bottom (o : Op) : ℕ := (o.wires.max?).getD 0

/-- Two operations fit into one column if the lines between their cells do not meet. -/
def apart (o p : Op) : Bool := o.bottom < p.top || p.bottom < o.top

end Op

section
variable {Q : Type} [Fintype Q] [DecidableEq Q] [W : Wires Q]

def place (q : Q) : ℕ := (W.all.map (·.1)).idxOf q

/-- The letters of a Pauli operator with their wires, and its sign, which is `?` for `± i`. -/
def letters (P : Pauli Q) : String × List (ℕ × String) :=
  let l := W.all.filterMap fun (q, _) =>
    if P.x q = 1 then some (place q, if P.z q = 1 then "Y" else "X")
    else if P.z q = 1 then some (place q, "Z") else none
  let phase := (P.phase - ((l.filter (·.2 = "Y")).length : ZMod 4)).val
  (if phase = 0 then "" else if phase = 2 then "-" else "?", l)

/-- `c` controls what stands at `t`; it names the wire, if there could be another gate for it. -/
def controlled (c t : Q) (target named : String) : Op where
  cells := [(place c, s!"\\bullet : link={(place t : ℤ) - place c}"), (place t, named)]
  alone := [(place c, "\\bullet"), (place t, target)]

/-- Every cell is joined to the next one below it. -/
def joined : List (ℕ × String) → List (ℕ × String)
  | (i, a) :: (j, b) :: l => (i, s!"{a}, link={(j : ℤ) - i}") :: joined ((j, b) :: l)
  | l => l

def signed (s : String) : List (ℕ × String) → List (ℕ × String)
  | (i, a) :: l => (i, s ++ a) :: l
  | [] => []

def ofGate : CliffordGate Q → Op
  | .H j => { cells := [(place j, "H")] }
  | .S j => { cells := [(place j, "S")] }
  | .CNOT c t _ => controlled c t "\\oplus" "\\oplus"
  | .CZ a b _ => controlled a b "\\bullet" "\\bullet : link=none"
  | .pauli P => let (s, l) := letters P; { cells := signed s l }

def ofInstr : CircuitInstr Q → Op
  | .gate g => ofGate g
  | .mpp P => match letters P with
    | (s, [(i, a)]) => { cells := [(i, s!"{s}M_{a}")], ends := true }
    | (s, l) => { cells := joined (signed s (l.map fun (i, a) => (i, a ++ " : round"))) }

/-- A flat list as moments: every operation as early as its wires are free. -/
def early (ops : List Op) : List (List Op) :=
  let step := fun (st : List (List Op) × List (ℕ × ℕ)) (o : Op) =>
    let (moments, busy) := st
    let t := o.wires.foldl (fun t q => max t ((busy.lookup q).getD 0)) 0
    let moments := if t < moments.length then moments.modify t (· ++ [o]) else moments ++ [[o]]
    (moments, o.wires.map (·, t + 1) ++ busy)
  ((ops.filter (!·.cells.isEmpty)).foldl step ([], [])).1

/-- The columns of a moment: every operation goes into the first one that has room. -/
def columns (moment : List Op) : List (List Op) :=
  let add := fun (cs : List (List Op)) (o : Op) =>
    match cs.findIdx? (·.all o.apart) with
    | some i => cs.modify i (· ++ [o])
    | none => cs ++ [[o]]
  (moment.mergeSort fun o p => o.top ≤ p.top).foldl add []

/-- What stands on the wire `i`, from the left to the right.  A measurement after which nothing
follows ends the wire; else it runs to the right end of the picture. -/
def row (cs : List (List Op)) (i : ℕ) : List String :=
  let cell := fun (c : List Op) => c.findSome? fun o =>
    ((if c.length = 1 then o.alone else o.cells).lookup i).map (·, o.ends)
  let cells := cs.map cell
  match cells.reverse.dropWhile Option.isNone with
  | some (a, true) :: before => before.reverse.map write ++ [a ++ " : right=none"]
  | _ => cells.map write ++ [""]
where
  write : Option (String × Bool) → String
    | some (a, _) => a
    | none => ""

def text (Q : Type) [W : Wires Q] (moments : List (List Op)) : String :=
  let cs := (moments.filter (!·.isEmpty)).flatMap columns
  let rows := W.all.zipIdx.map fun ((_, name), i) => " & ".intercalate (name :: row cs i)
  "\\circuit{ " ++ " \\\\\n  ".intercalate rows ++ " }"

/-- A circuit with its moments. -/
def circuit (C : MomentCircuit Q) : String := text Q (List.map (List.map ofInstr) C)

/-- A circuit without moments; they are chosen here. -/
def flat (C : List (CircuitInstr Q)) : String := text Q (early (C.map ofInstr))

end

/-! ### Syndrome extraction

`CSSExtraction.circ` is noncomputable, because its order comes from `Fintype.equivFin`; its slots
are not.  `slots_perm_circ` says that the circuit drawn here is that of the library up to the
order of operations of the same kind. -/

section
open CSSExtraction

variable {n : ℕ} (S : Sched (Fin n)) (T : ℕ)

instance : Wires (Qb (Fin n) S T) where
  all := (List.finRange n).map (fun q => (dq q, s!"{q.val} : qubit")) ++
    (List.finRange (T + 1)).flatMap fun r =>
      (List.finRange S.nX).map (fun a => (xa r a, s!"X_\{{a.val}}^\{{r.val}} : qubit, red")) ++
      (List.finRange S.nZ).map (fun b => (zb r b, s!"Z_\{{b.val}}^\{{r.val}} : qubit, blue"))

/-- The slots in the order of `circ`; the last readouts in the order of the data qubits. -/
def slots : List (Slot (Fin n) S T) :=
  (List.finRange (T + 1)).flatMap (fun r =>
    (List.finRange S.K).map fun i => Sum.inl (r, (rEquiv S).symm i)) ++
  (List.finRange n).map Sum.inr

theorem mem_slots (σ : Slot (Fin n) S T) : σ ∈ slots S T := by
  rcases σ with ⟨r, o⟩ | q
  · refine List.mem_append_left _ (List.mem_flatMap.2 ⟨r, List.mem_finRange r, ?_⟩)
    exact List.mem_map.2 ⟨rEquiv S o, List.mem_finRange _, by rw [Equiv.symm_apply_apply]⟩
  · exact List.mem_append_right _ (List.mem_map.2 ⟨q, List.mem_finRange q, rfl⟩)

theorem nodup_slots : (slots S T).Nodup := by
  refine List.Nodup.append ?_ ((List.nodup_finRange n).map Sum.inr_injective) ?_
  · refine List.nodup_flatMap.2 ⟨fun r _ => (List.nodup_finRange _).map ?_, ?_⟩
    · intro i j h
      simpa using h
    · refine (List.nodup_finRange _).imp fun {r r'} h => ?_
      simp only [Function.onFun, List.Disjoint, List.mem_map]
      rintro _ ⟨i, _, rfl⟩ ⟨j, _, h'⟩
      simp only [Sum.inl.injEq, Prod.mk.injEq] at h'
      exact h h'.1.symm
  · intro σ h h'
    obtain ⟨r, _, h⟩ := List.mem_flatMap.1 h
    obtain ⟨i, _, rfl⟩ := List.mem_map.1 h
    obtain ⟨q, _, h'⟩ := List.mem_map.1 h'
    exact Sum.inr_ne_inl h'

/-- What is drawn is the circuit `circ S T` of the library, up to a permutation. -/
theorem slots_perm_circ : ((slots S T).map slotInstr).Perm (circ S T) := by
  have h : circ S T = ((List.finRange _).map (slotEquiv (S := S) (T := T)).symm).map slotInstr := by
    rw [circ, List.ofFn_eq_map, List.map_map]; rfl
  rw [h]
  refine List.Perm.map _ ((List.perm_ext_iff_of_nodup (nodup_slots S T)
    ((List.nodup_finRange _).map (Equiv.injective _))).2 fun σ => ?_)
  exact ⟨fun _ => List.mem_map.2 ⟨slotEquiv σ, List.mem_finRange _, Equiv.symm_apply_apply _ _⟩,
    fun _ => mem_slots S T σ⟩

def extraction : String := flat ((slots S T).map (slotInstr (S := S)))

end

/-! ### The samples -/

/-- The schedule of the repetition code on `n + 1` qubits. -/
def repetition (n : ℕ) : CSSExtraction.Sched (Fin (n + 1)) where
  nX := 0
  nZ := n
  W := 2
  sX := fun a _ => a.elim0
  sZ := fun b k => some ⟨b.val + k.val, by have := b.isLt; have := k.isLt; omega⟩

/-- The checks of Steane's code, measured in the order in which they are written. -/
def steane : CSSExtraction.Sched (Fin 7) where
  nX := 3
  nZ := 3
  W := 4
  sX a k := some (hamming a k)
  sZ b k := some (hamming b k)
where
  hamming : Fin 3 → Fin 4 → Fin 7 := ![![0, 2, 4, 6], ![1, 2, 5, 6], ![3, 4, 5, 6]]

end Picture

open Picture in
#eval show IO Unit from do
  let sample (source title text : String) := IO.println s!"## {source} | {title}\n{text}"
  IO.println "% written by lean/Circuit.lean, do not edit"
  sample "FTQCLean bellCircuit" "A circuit of the library, printed by Lean" (circuit bellCircuit)
  sample "FTQCLean circ" "Two rounds of syndrome extraction for the repetition code"
    (extraction (repetition 2) 1)
  sample "FTQCLean circ" "Syndrome extraction for the code of Steane" (extraction steane 0)
