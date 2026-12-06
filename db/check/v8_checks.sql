-- ex-day：DB V8 の確認（駅の場所の中の同じ路線に、名前の違う計算の中の駅を持てる。F06「データの形」1、#163）
--
-- サンプルデータ（db/sample/R__sample_data.sql）を入れた DB で流す。全体を1つのトランザクションで行い、
-- 最後に ROLLBACK するので、データは変わらない。失敗したところで止まる（ERROR: NG: ...）。
--
--   docker compose exec -T db psql -U exday exday -v ON_ERROR_STOP=1 < db/check/v8_checks.sql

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

-- 23505 unique_violation

-- 1. 同じ駅の場所・同じ路線でも、名前が違えば別の駅として足せる（N02 の更新で、まとまりの一部の路線だけ名前が変わった駅）
INSERT INTO reach.station (place_id, line_id, name, geom)
SELECT s.place_id, s.line_id, '新しい名前の桜木町', s.geom
  FROM reach.station s JOIN reach.line l ON l.id = s.line_id
 WHERE l.operator = '東日本旅客鉄道' AND l.name = '根岸線' AND s.name = '桜木町';
SELECT pg_temp.expect('同じ駅の場所・同じ路線に、名前の違う駅を足せる',
    (SELECT count(*) FROM reach.station s JOIN reach.line l ON l.id = s.line_id
      WHERE l.operator = '東日本旅客鉄道' AND l.name = '根岸線'
        AND s.place_id = (SELECT place_id FROM reach.station WHERE name = '桜木町' AND line_id = l.id)) = 2);

-- 2. 同じ駅の場所・同じ路線・同じ名前の駅は1つだけ
SELECT pg_temp.expect_error('同じ駅の場所・同じ路線・同じ名前の駅', $q$
    INSERT INTO reach.station (place_id, line_id, name, geom)
    SELECT s.place_id, s.line_id, s.name, s.geom
      FROM reach.station s JOIN reach.line l ON l.id = s.line_id
     WHERE l.operator = '東日本旅客鉄道' AND l.name = '根岸線' AND s.name = '桜木町'
$q$, '23505');

ROLLBACK;
