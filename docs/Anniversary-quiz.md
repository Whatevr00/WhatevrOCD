# Anniversary quiz

Auto Quest selects known correct answers for Historian Llore (110034) and
Historian Ju'pa (110035) during **A Time to Reflect**. Enable the existing
Auto Quest checkbox, open the historian's quiz, and the answer is selected.
The normal quest acceptance and turn-in behavior still applies.

The 100 answer option IDs come from
[A Time to Reflect Solver, revision 6 / v1.0.5](https://wago.io/CNuQmnmvt/6).
Matching IDs avoids dependence on English text or answer order. The aura's
unresolved option ID `0` is omitted. New questions, changed IDs, and menus
containing multiple known answer IDs stay available for manual selection.
WeakAuras is not required.

Answers follow Auto Quest's enabled state and account-wide NPC exclusions
(`/what autoquest ignore` and `/what autoquest allow`). Automatic Gossip
Selection leaves these historians to Auto Quest.

For manual testing after syncing: reload WoW, enable Auto Quest, accept the
daily, and open a quiz. Verify the quest gets credit for the automatic answer
and can be turned in. Repeat with Auto Quest disabled and with the historian
excluded; both should leave the answer untouched. Also enable Automatic
Gossip Selection and verify it does not select an extra historian option.
