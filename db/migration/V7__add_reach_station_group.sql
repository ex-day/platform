-- ex-day：DB V7。寄り道の到達圏（F06）で、同じ名前で駅の場所が分かれている駅を1つの駅として扱う（Issue #163）
--
-- 設計：docs/ui/functions/F06-detour-reach.md「データの形」1
--
-- N02 の駅グループ（乗換できるまとまり）から駅の場所を作ると、同じ駅の中で乗り換えられるのに、駅の場所が2つに分かれる駅が
-- ある（東京の京葉線、池袋の副都心線、武蔵小杉の横須賀線。PR #174）。2026-11-27 の決定（#163）：
-- - 物理的な駅（駅の場所・位置）は残し、利用者に見せる論理的な駅のまとまりを別に持つ
-- - 探索では、まとまりの駅の場所どうしに乗換の辺を足す（始めは今の固定の10分。移動の時間を0にしない）
-- - 駅の候補はまとまりごとに見せる。歩きは物理的な駅の位置から測る
-- まとめる駅は、人が tools/reach/station_groups.toml に書き（同じ駅の中で乗り換えられることを確かめて）、版を作るときに
-- この表へ写す。切り戻した版は、その版を作ったときのまとまりのまま。

CREATE TABLE reach.build_station_group (
    build_id       bigint NOT NULL REFERENCES reach.build (id) ON DELETE CASCADE,
    place_id       bigint NOT NULL REFERENCES place (id),
    main_place_id  bigint NOT NULL REFERENCES place (id),
    PRIMARY KEY (build_id, place_id),
    CHECK (place_id <> main_place_id)
);
COMMENT ON TABLE reach.build_station_group IS 'この版で1つの駅としてまとめた駅の場所。まとまりの中の主でない駅の場所（place_id）と、主の駅の場所（main_place_id。駅の候補に出す駅）。主の駅の場所は行を持たない。tools/reach/station_groups.toml の定義を、版を作るときに写したもの';
CREATE INDEX reach_build_station_group_main_idx ON reach.build_station_group (build_id, main_place_id);
