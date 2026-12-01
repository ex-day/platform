-- ex-day：DB V7 の確認（1つの駅にまとめる駅。F06「データの形」1、#163）
--
-- サンプルデータ（db/sample/R__sample_data.sql）を入れた DB で流す。全体を1つのトランザクションで行い、
-- 最後に ROLLBACK するので、データは変わらない。失敗したところで止まる（ERROR: NG: ...）。
--
--   docker compose exec -T db psql -U exday exday -v ON_ERROR_STOP=1 < db/check/v7_checks.sql

\set ON_ERROR_STOP 1
BEGIN;
SET CONSTRAINTS ALL IMMEDIATE;

CREATE FUNCTION pg_temp.expect_error(label text, stmt text, expected text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE stmt;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE = expected THEN
            RAISE NOTICE 'OK: % (%)', label, SQLSTATE;
            RETURN;
        END IF;
        RAISE EXCEPTION 'NG: % は % で拒まれるはずが % (%)', label, expected, SQLSTATE, SQLERRM;
    END;
    RAISE EXCEPTION 'NG: % が拒まれなかった', label;
END $$;

CREATE FUNCTION pg_temp.expect(label text, ok boolean) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NG: %', label; END IF;
    RAISE NOTICE 'OK: %', label;
END $$;

-- 23514 check_violation、23505 unique_violation、23503 foreign_key_violation

-- 1. まとまり：主でない駅の場所と主の駅の場所。同じ駅の場所どうしにはできない。版の中で、同じ駅の場所は1つのまとまりだけ
INSERT INTO reach.build_station_group (build_id, place_id, main_place_id)
SELECT b.id, (SELECT id FROM place WHERE name = '石川町駅'), (SELECT id FROM place WHERE name = '桜木町駅')
  FROM reach.build b WHERE b.version = 'sample.1';
SELECT pg_temp.expect('まとまりの行を足せる', (SELECT count(*) FROM reach.build_station_group) = 1);
SELECT pg_temp.expect_error('主と同じ駅の場所', $q$
    INSERT INTO reach.build_station_group (build_id, place_id, main_place_id)
    SELECT b.id, p.id, p.id FROM reach.build b, place p WHERE b.version = 'sample.1' AND p.name = '横浜駅'
$q$, '23514');
SELECT pg_temp.expect_error('同じ版で同じ駅の場所を2つのまとまりに', $q$
    INSERT INTO reach.build_station_group (build_id, place_id, main_place_id)
    SELECT b.id, (SELECT id FROM place WHERE name = '石川町駅'), (SELECT id FROM place WHERE name = '横浜駅')
      FROM reach.build b WHERE b.version = 'sample.1'
$q$, '23505');
SELECT pg_temp.expect_error('ない版', $q$
    INSERT INTO reach.build_station_group (build_id, place_id, main_place_id)
    SELECT -1, (SELECT id FROM place WHERE name = '鶴見駅'), (SELECT id FROM place WHERE name = '横浜駅')
$q$, '23503');

-- 2. 版を消すと、その版のまとまりも消える
DELETE FROM reach.build WHERE version = 'sample.1';
SELECT pg_temp.expect('版を消すとまとまりも消える', NOT EXISTS (SELECT 1 FROM reach.build_station_group));

ROLLBACK;
\echo 'v7_checks: すべて OK（変更は ROLLBACK した）'
