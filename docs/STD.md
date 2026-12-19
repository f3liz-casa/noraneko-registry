<!-- このファイルは scripts/docs.rb が drops/std*/drop.toml から書いた。手で直さず、元を直して `ruby scripts/docs.rb` -->
# std: drop の標準の土台

`std` に依存すると、下の lib drop が一緒に付いてくる。版はいまの台帳の木にあるもの。
logic を書くときの言葉(view と effect のことば、タブのことば)は [REFERENCE-TSUBAKI](REFERENCE-TSUBAKI.md)、許可と effect の表は [ABI](ABI.md)。

| drop | 版 | std が許す範囲 | 何か |
|---|---|---|---|
| [`std`](../drops/std/) | 1.19.0 | — | drop の標準の土台: std-actor + std-preact-xul + std-prefs + std-tsubaki-runtime + std-context-menu + std-settings |
| [`std-actor`](../drops/std-actor/) | 1.1.0 | `1` | drop の殻: logic の三つの door(setup / start / dispatch)を呼んで、view を描き、effect を carry out する。actor.ts を書かない drop の中身 |
| [`std-context-menu`](../drops/std-context-menu/) | 1.0.2 | `1` | 本体の menu に行を混ぜるときの作法: 行は popup の直接の子に、押されたタブの目印を行へ、CSS で消えた行に hidden を渡す |
| [`std-preact-xul`](../drops/std-preact-xul/) | 1.2.2 | `1.2` | preact(src から)と、置いたものが自分で戻る mount / useSignalValue。並び替えは moveBefore(取り出さない移動)。drop の view の土台 |
| [`std-prefs`](../drops/std-prefs/) | 1.0.2 | `1` | about:config の pref を、schema 一枚から一本ずつ。読みは signal、書きは set、既定値は default branch に |
| [`std-settings`](../drops/std-settings/) | 1.0.2 | `1` | about:nora:settings のこの drop の箱を待って、その中に置き場所を返す |
| [`std-tsubaki-runtime`](../drops/std-tsubaki-runtime/) | 0.16.0 | `0.16` | Tsubaki(Julia の書き心地の小さな言語)の runtime と、その最初の言葉(ops/std.tsubaki: get(d, :key, 既定) / copy / put / merge、40px の単位、view と effect のことば、色の棚 Theme)。a[begin + i] と begin ... end が書ける。言葉は t(:鍵) で書けて、字は drop の strings.toml から(選ぶのは殻)。タブのことば(見ていてほしい出来事、目印と覚書、字を打つ欄) |
