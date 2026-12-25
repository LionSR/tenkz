import FTQCLean.FT.CircuitMemory.Extraction
import Picture

/-!
# Pictures of circuits in FTQCLean

This prints `samples/lean.txt`; `tests/lean.sh` compares the two.
-/

namespace Picture

/-! ### Syndrome extraction

`CSSExtraction.circ` is noncomputable, because its order comes from `Fintype.equivFin`; its slots
are not.  `slots_perm_circ` says that the circuit drawn here is that of the library up to the
order of operations of the same kind. -/

section
open CSSExtraction

variable {n : ℕ} (S : Sched (Fin n)) (T : ℕ)

instance : Wires (Qb (Fin n) S T) where
  all := (List.finRange n).map dq ++ (List.finRange (T + 1)).flatMap fun r =>
    (List.finRange S.nX).map (xa r) ++ (List.finRange S.nZ).map (zb r)
  name
    | .inl q => toString q.val
    | .inr (.inl (r, a)) => s!"X_\{{a.val}}^\{{r.val}}"
    | .inr (.inr (r, b)) => s!"Z_\{{b.val}}^\{{r.val}}"
  options
    | .inl _ => none
    | .inr (.inl _) => some "red"
    | .inr (.inr _) => some "blue"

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
  IO.println "% written by lean/Samples.lean, do not edit"
  sample "FTQCLean bellCircuit" "A circuit of the library, printed by Lean" (circuit bellCircuit)
  sample "FTQCLean circ" "Two rounds of syndrome extraction for the repetition code"
    (extraction (repetition 2) 1)
  sample "FTQCLean circ" "Syndrome extraction for the code of Steane" (extraction steane 0)
