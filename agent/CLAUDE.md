@AGENTS.md

## Orca Milestone 向けのタスク記録

- 作業を始めるときは TaskCreate で手順ごとにタスクを作り、どのタスクにも共通の `metadata: {"goal": "<依頼の目的を1行で>"}` を付ける。進捗は TaskUpdate で更新する。
- ゴールを変えるときは、次のゴールのタスクを作る前に、同じセッションの前のゴールの未完了タスクだけを実態に応じて completed か deleted にする。
