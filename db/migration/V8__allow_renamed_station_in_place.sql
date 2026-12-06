-- ex-day：DB V8。寄り道の到達圏（F06）で、駅の場所の中の同じ路線に、名前の違う計算の中の駅を持てるようにする（Issue #163）
--
-- 設計：docs/ui/functions/F06-detour-reach.md「データの形」1
--
-- N02 の更新で、駅のまとまり（N02 のグループ）の一部の路線だけ駅名が変わると、その駅は同じ駅の場所（ほかの路線の駅から
-- 決まる）・同じ路線で、名前だけが違う駅になる。V3 の一意（line_id, place_id）では新しい名前の駅を足せず、古い名前の駅に
-- 結び付いて、名前の変更が版に反映されず、駅の増減にも出なかった（PR #181 のレビュー）。
-- 一意を（line_id, place_id, name）にして、名前が変わったら新しい駅の行を足す。古い駅の行は、古い版のグラフ（station_node）
-- から指されたまま残るので、切り戻すと古い名前に戻る。今ある駅は、版ごとに「その版のグラフに点がある駅」で決める（#163）。

ALTER TABLE reach.station DROP CONSTRAINT station_line_id_place_id_key;
ALTER TABLE reach.station ADD CONSTRAINT station_line_id_place_id_name_key UNIQUE (line_id, place_id, name);

COMMENT ON TABLE reach.station IS '計算の中の駅（路線ごとの駅1行。N02 の駅）。place_id は駅の場所（乗換できるまとまり）。同じ駅の場所・同じ路線でも、名前が違えば別の行（N02 の更新での名前の変更。DB V8）。どの駅を使うかは版のグラフ（station_node）で決まる。駅の場所の種類が「駅」であることは制約のトリガーで守る';
