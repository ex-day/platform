-- tools/reach/tests/rail_rename_assert.sql：2年目の build_rail.sql・station_changes.sql のあとに流す確かめ（最後に ROLLBACK）
CREATE FUNCTION pg_temp.r_expect(label text, ok boolean) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NG: %', label; END IF;
    RAISE NOTICE 'OK: %', label;
END $$;

-- 版のグラフにある駅（路線・名前・駅の場所）
CREATE TEMP VIEW r_build_station AS
SELECT DISTINCT b.version, l.name AS line, s.id AS station_id, s.name, s.place_id
  FROM reach.station_node sn JOIN reach.build b ON b.id = sn.build_id
  JOIN reach.station s ON s.id = sn.station_id JOIN reach.line l ON l.id = s.line_id
 WHERE b.version IN ('test.rail.1', 'test.rail.2');

SELECT pg_temp.r_expect('1年目の版：イ・ロ（X線）、ロ・ハ（Y線）',
    (SELECT string_agg(line || ':' || name, ',' ORDER BY line, name) FROM r_build_station WHERE version = 'test.rail.1')
    = 'X線:イ,X線:ロ,Y線:ハ,Y線:ロ');
SELECT pg_temp.r_expect('2年目の版：イ・ロ（X線）、ニ・ホ（Y線）。古い名前に結び付かない',
    (SELECT string_agg(line || ':' || name, ',' ORDER BY line, name) FROM r_build_station WHERE version = 'test.rail.2')
    = 'X線:イ,X線:ロ,Y線:ニ,Y線:ホ');

-- 一部の路線だけの名前の変更：Y線のニは、X線のロと同じ駅の場所で、Y線のロとは別の駅
SELECT pg_temp.r_expect('Y線のニ：X線のロ・Y線のロと同じ駅の場所、Y線のロとは別の駅',
    (SELECT place_id FROM r_build_station WHERE version = 'test.rail.2' AND line = 'Y線' AND name = 'ニ')
      = (SELECT place_id FROM r_build_station WHERE version = 'test.rail.2' AND line = 'X線' AND name = 'ロ')
    AND (SELECT place_id FROM r_build_station WHERE version = 'test.rail.2' AND line = 'Y線' AND name = 'ニ')
      = (SELECT place_id FROM r_build_station WHERE version = 'test.rail.1' AND line = 'Y線' AND name = 'ロ')
    AND (SELECT station_id FROM r_build_station WHERE version = 'test.rail.2' AND line = 'Y線' AND name = 'ニ')
      <> (SELECT station_id FROM r_build_station WHERE version = 'test.rail.1' AND line = 'Y線' AND name = 'ロ'));

-- 名前が変わらない駅は、年度で駅コードが変わっても同じ駅
SELECT pg_temp.r_expect('X線のイ・ロ：1年目と2年目で同じ駅、駅コードは年度ごとに2つ',
    (SELECT count(DISTINCT station_id) FROM r_build_station WHERE line = 'X線') = 2
    AND (SELECT count(*) FROM reach.station_source ss
           WHERE ss.station_id IN (SELECT station_id FROM r_build_station WHERE line = 'X線')) = 4);

-- 乗換：2年目の版で、同じ駅の場所の X線のロと Y線のニの点どうしに乗換の辺がある
SELECT pg_temp.r_expect('2年目の版：ロ（X線）とニ（Y線）の間に乗換の辺',
    EXISTS (SELECT 1 FROM reach.edge e
              JOIN reach.station_node a ON a.node_id = e.source JOIN reach.station sa ON sa.id = a.station_id
              JOIN reach.station_node b ON b.node_id = e.target JOIN reach.station sb ON sb.id = b.station_id
             WHERE e.build_id = current_setting('reach.build_id')::bigint AND e.kind = 'TRANSFER'
               AND a.build_id = e.build_id AND b.build_id = e.build_id
               AND ((sa.name = 'ロ' AND sb.name = 'ニ') OR (sa.name = 'ニ' AND sb.name = 'ロ'))));

-- 切り戻し：1年目の版のグラフは、古い名前の駅（Y線のロ・ハ）を指したまま
SELECT pg_temp.r_expect('1年目の版のグラフは古い名前のまま（切り戻すと古い名前に戻る）',
    (SELECT count(*) FROM r_build_station WHERE version = 'test.rail.1' AND name IN ('ロ', 'ハ') AND line = 'Y線') = 2);

-- 駅の増減：ロ → ニは「名前が変わった」、ハ・ホは駅の場所ごと変わったので「なくなった」「増えた」
SELECT pg_temp.r_expect('駅の増減：増えた ホ、なくなった ハ、名前が変わった ロ → ニ（どれも Y線）',
    (SELECT string_agg(state || ':' || coalesce(old_name || '→', '') || name || ':' || line, ',' ORDER BY state)
       FROM station_change)
    = 'added:ホ:テスト改名鉄道 Y線,removed:ハ:テスト改名鉄道 Y線,renamed:ロ→ニ:テスト改名鉄道 Y線');
ROLLBACK;
