-- tools/reach/tests/prune_case_no_active_assert.sql：prune_case_rollback_assert.sql（使っている版をなくした）→ prune_builds.sql のあと（最後に ROLLBACK）
SELECT pg_temp.p_expect('使っている版がないときの片付け：何も消さない',
    NOT EXISTS (SELECT 1 FROM prune_plan WHERE action = 'delete'));
ROLLBACK;
