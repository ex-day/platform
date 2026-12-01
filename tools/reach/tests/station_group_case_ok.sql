-- tools/reach/tests/station_group_case_ok.sql：T3 をまとめる。主は A線の T3 の駅の場所、もう1つは K線の T3 の駅の場所（約 180m）
INSERT INTO svc_station_group VALUES (1, 'T3');
INSERT INTO svc_station_group_place VALUES (1, 1, 'テスト鉄道', 'A線'), (1, 2, 'テスト鉄道', 'K線');
