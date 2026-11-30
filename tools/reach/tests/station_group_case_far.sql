-- tools/reach/tests/station_group_case_far.sql：主から 1 km より離れた駅の場所がある T4 をまとめようとすると失敗する
INSERT INTO svc_station_group VALUES (1, 'T4');
