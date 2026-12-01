-- tools/reach/tests/station_group_case_far.sql：主から 1 km より離れた駅の場所（K線の T4。約 2.7km）をまとめようとすると失敗する
INSERT INTO svc_station_group VALUES (1, 'T4');
INSERT INTO svc_station_group_place VALUES (1, 1, 'テスト鉄道', 'B線'), (1, 2, 'テスト鉄道', 'K線');
