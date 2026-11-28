# Trinity Siege — サウンド一覧 v0.1

制作：BGM＝`tools/audio/compose_bgm.py` → MIDI → fluidsynth＋GM SoundFont → OGG（music-composer MCP と同じ方式を手元で実行）、SE＝game-sfx MCP。全点を仮音源でそろえ済み（`assets/audio/`）。
品質が足りない箇所（特にオーケストラと重厚な魔法音）は、後で市販素材などへの差し替えを前提にする。
形式：BGM は OGG（ループ点を設定）、SE は WAV。バス：Master / BGM / SE / UI。

## BGM
| id | 場面 | 雰囲気 | テンポ | ループ |
|---|---|---|---|---|
| bgm_title | ホーム | 壮大・希望。金管とストリングス、三角モチーフの 3 音 | 90 | ○ |
| bgm_deck | リーダー・デッキ・設定・履歴 | 静かな戦略、ハープとピアノ | 80 | ○ |
| bgm_vs | マッチング | 鼓動のような打楽器、緊張の上昇 | 120 | ○ |
| bgm_place | 配置 | 抑えた緊張、低弦のオスティナート | 100 | ○ |
| bgm_battle | 戦闘 | 壮大な戦闘曲、合唱的な和音 | 140 | ○ |
| bgm_battle_sd | サドンデス | bgm_battle の上に重ねる打楽器・不協和のレイヤー | 140 | ○ |
| jgl_round_win / jgl_round_lose | ラウンド結果 | 短いジングル（3〜4 秒） | — | × |
| bgm_victory / bgm_defeat | 最終結果 | 凱歌 ／ 静かな余韻 | — | ○ |
| bgm_challenge | 週次チャレンジ | bgm_title の短調アレンジ | 96 | ○ |

## SE
| 区分 | id |
|---|---|
| UI | ui_hover, ui_click, ui_confirm, ui_cancel, ui_card_select, ui_place, ui_remove, ui_denied（コスト不足）, ui_wipe（遷移） |
| ユニット | sw_knight_attack, sw_heal, sw_wizard_cast, sw_wizard_impact, sw_assassin_tp_out, sw_assassin_tp_in, sw_assassin_special, sw_arrow_shot, sw_arrow_hit, sw_slime_attack, sw_slime_pop, sw_unit_die |
| 被弾 | hit_phys, hit_magic, hit_tower |
| タワー | tw_shot_phys, tw_shot_magic, tw_crumble, tw_collapse, main_collapse |
| 進行 | round_horn（開戦の角笛）, countdown_tick, time_warning（残り 10 秒）, sudden_death, cutin_whoosh, result_stamp |
- ゲーム内の id はファイル名（`assets/audio/se/<id>.wav`、`assets/audio/bgm/<id>.ogg`）。`resources.csv` の `se_` 接頭辞は資材 ID 用で、ゲーム内 id には付けない。
- 同じ SE が同じ Tick に大量に鳴る（スライム 100 体など）ときは、同時発音数を種類ごとに上限 4 に制限し、音量を合算で調整する。
