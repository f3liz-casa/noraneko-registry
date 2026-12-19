#!/usr/bin/env ruby
# SPDX-License-Identifier: MPL-2.0
#
#   ruby scripts/docs.rb           # docs/ABI.md と docs/STD.md を書き直す
#   ruby scripts/docs.rb --check   # 書き直すと変わるなら 1 で終わる(CI 向け)
#
# 二枚とも手で書かない。ABI.md は abi/v1.json から、STD.md は drops/std*/drop.toml から生まれる。
# abi/v1.json の note にある「ここから四つが読む: 殻、build、店の画面、docs」の、docs の一つがこれ。

require "json"

ROOT = File.expand_path("..", __dir__)
HEAD = "<!-- このファイルは scripts/docs.rb が %s から書いた。手で直さず、元を直して `ruby scripts/docs.rb` -->\n"

# 表の一つの枡。地の文の < > は HTML にされないように書き換える(`` の中はそのまま)
def esc(t) = t.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")

def cell(v)
  s = case v
      when nil then ""
      when Array then v.map { |x| "`#{x}`" }.join(", ")
      when Hash then v.map { |k, x| "`#{k}`: #{x.is_a?(String) ? esc(x) : "`#{x}`"}" }.join("<br>")
      else esc(v)
      end
  s.gsub("|", "\\|").gsub("\n", " ")
end

def abi_md
  abi = JSON.parse(File.read(File.join(ROOT, "abi/v1.json"), encoding: "UTF-8"))
  out = +""
  out << format(HEAD, "abi/v1.json")
  out << "# ABI #{abi['abi']}: drop に許すこと\n\n"
  out << "#{abi['note']}\n\n" if abi["note"]

  out << "## permissions\n\n"
  out << "drop.toml に書いて、入れる人の画面に出る許可。`ja` が画面に出る字。\n\n"
  out << "| 名前 | 形 | 画面に出る字 | 注 |\n|---|---|---|---|\n"
  abi["permissions"].each do |name, p|
    ja = p["levels"] ? p["levels"].map { |lv, t| "**#{lv}**: #{esc(t)}" }.join("<br>") : cell(p["ja"])
    out << "| `#{name}` | #{p['shape']} | #{ja} | #{cell(p['note'])} |\n"
  end

  out << "\n## effects\n\n"
  out << "logic が返せる effect。要る permission が無ければ殻が断る。\n\n"
  out << "| effect | 引数 | 要る permission | 何をする |\n|---|---|---|---|\n"
  abi["effects"].each do |name, e|
    perm = e["permission"] ? "`#{e['permission']}`#{e['level'] ? " (#{e['level']})" : ''}" : "なし"
    out << "| `#{name}` | #{cell(e['args'])} | #{perm} | #{cell(e['ja'])} |\n"
  end

  out << "\n## facts\n\n"
  out << "`Ask` で訊ける事実。\n\n"
  out << "| fact | 要る permission | 何か |\n|---|---|---|\n"
  abi["facts"].each do |name, f|
    out << "| `#{name}` | #{f['permission'] ? "`#{f['permission']}`" : 'なし'} | #{cell(f['ja'])} |\n"
  end

  (abi.keys - %w[abi note permissions effects facts]).each do |key|
    v = abi[key]
    out << "\n## #{key}\n\n"
    case v
    when Hash
      out << "#{v['note']}\n\n" if v["note"]
      rows = v.reject { |k, _| k == "note" }
      next if rows.empty?
      out << "| 名前 | 中身 |\n|---|---|\n"
      rows.each do |k, x|
        x = x.is_a?(Hash) && x.size == 1 && x["ja"] ? x["ja"] : x
        out << "| `#{k}` | #{cell(x)} |\n"
      end
    when Array then out << "#{cell(v)}\n"
    else out << "`#{v}`\n"
    end
  end
  out
end

def toml_str(toml, key) = toml[/^#{key}\s*=\s*"([^"]*)"/, 1]

def std_md
  dirs = Dir[File.join(ROOT, "drops/std*")].select { |d| File.file?(File.join(d, "drop.toml")) }.sort
  umbrella = dirs.find { |d| File.basename(d) == "std" }
  rows = dirs.map do |d|
    t = File.read(File.join(d, "drop.toml"), encoding: "UTF-8")
    { dir: File.basename(d), name: toml_str(t, "name"), version: toml_str(t, "version"), note: toml_str(t, "note") }
  end
  compat = {}
  if umbrella
    t = File.read(File.join(umbrella, "drop.toml"), encoding: "UTF-8")
    section = t[/^\[compat\]\s*\n((?:(?!\[).*\n?)*)/, 1].to_s
    section.scan(/^\s*([a-z0-9][a-z0-9._-]*)\s*=\s*"([^"]+)"/) { |k, v| compat[k] = v }
  end

  out = +""
  out << format(HEAD, "drops/std*/drop.toml")
  out << "# std: drop の標準の土台\n\n"
  out << "`std` に依存すると、下の lib drop が一緒に付いてくる。版はいまの台帳の木にあるもの。\n"
  out << "logic を書くときの言葉(view と effect のことば、タブのことば)は [REFERENCE-TSUBAKI](REFERENCE-TSUBAKI.md)、"
  out << "許可と effect の表は [ABI](ABI.md)。\n\n"
  out << "| drop | 版 | std が許す範囲 | 何か |\n|---|---|---|---|\n"
  rows.each do |r|
    range = r[:dir] == "std" ? "—" : (compat[r[:name]] ? "`#{compat[r[:name]]}`" : "")
    out << "| [`#{r[:name]}`](../drops/#{r[:dir]}/) | #{r[:version]} | #{range} | #{cell(r[:note])} |\n"
  end
  out
end

targets = { "docs/ABI.md" => abi_md, "docs/STD.md" => std_md }
check = ARGV.include?("--check")
stale = []
targets.each do |rel, body|
  path = File.join(ROOT, rel)
  now = File.exist?(path) ? File.read(path, encoding: "UTF-8") : nil
  next if now == body
  if check
    stale << rel
  else
    File.write(path, body)
    puts "wrote #{rel}"
  end
end
if check && !stale.empty?
  warn "古い: #{stale.join(', ')}。`ruby scripts/docs.rb` で書き直して commit を"
  exit 1
end
