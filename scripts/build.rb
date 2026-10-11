#!/usr/bin/env ruby
# drops/<name>/ を registry の中だけで xpi にする(外の repo は使わない)。
#
#   ruby scripts/build.rb drops/<name>      → _build/<name>/{<actor>.xpi, manifest.json}
#   ruby scripts/build.rb --dev drops/<name>  手元の輪(版に四つ目を足す。scripts/dev.rb が使う)
#
# 1. _stage/<name>/ に tooling/webext-actors(build.ts、_shared、tsdown の設定、deno.lock)と drops/<name>/src/<actor>/ を並べる
# 2. deno task build(actor → _dist/<actor>/)
# 3. scripts/build-drop.rb(reproducible、syntax check、minify 禁止、source 同梱)
# manifest の source は「この registry の、この commit の、drops/<name>/src」。正体は drop.toml の uuid、name は札。
require "fileutils"

# --dev: 手元で組み直すたびに版が動く(scripts/dev.rb)。
# 同じ版のまま bytes だけ入れ替えても、その session では古い module が動く --
# `.sys.mjs` は ESM として URL で cache されていて、その URL に版が入っているから
# (docs/TRAPS.md「手元で見るとき」)。四つ目が動けば URL も動くので、当たらない。
# CI はこの旗を通らない。reproducible の約束は、そのまま。
dev = ARGV.delete("--dev")
dir = ARGV[0] or abort "usage: build.rb [--dev] drops/<name>"
root = File.expand_path("..", __dir__)

require "json"
require_relative "compat"

# drop.toml を読む(uuid / name / note / actors か lib+version / [deps])
# 殻が drop に許していることの表。ここから build も殻も店の画面も読む。
ABI_PATH = File.expand_path("../abi/v1.json", __dir__)
ABI = JSON.parse(File.read(ABI_PATH)).freeze

# [permissions] が abi の言葉で書かれているか。書き間違いは静かに無視されるのが
# いちばん困る(宣言が嘘になる)ので、ここで止める。
def check_permissions(dir, d)
  if d[:actor]&.key?("web_frame")
    abort "#{dir}/drop.toml: web_frame は [actor] ではなく [permissions] に書く\n" \
          "  [permissions]\n  web_frame = true"
  end
  d[:permissions].each do |name, value|
    spec = ABI["permissions"][name]
    abort "#{dir}/drop.toml: [permissions] に知らない名前 #{name}(abi/v1.json にあるのは #{ABI['permissions'].keys.join(', ')})" unless spec
    case spec["shape"]
    when "flag"
      abort "#{dir}/drop.toml: [permissions] #{name} は true か false" unless [true, false].include?(value)
    when "names"
      abort "#{dir}/drop.toml: [permissions] #{name} は名前の並び([\"a.b\", ...])" unless value.is_a?(Array)
    when "level"
      # 段は、その段の effect が殻に有るときだけ表に載っている。まだ無い段を
      # 書いた drop は、ここで止まる(黙って何も渡らないのが、いちばん困る)
      steps = spec["levels"].keys
      unless steps.include?(value)
        abort "#{dir}/drop.toml: [permissions] #{name} は #{steps.map(&:inspect).join(' か ')}(いま表に有るのはそれだけ)"
      end
    end
  end
end

# drops/<name>/src/<actor>/strings.toml -- 鍵 → 字を、ロケールごとに。
#
#   [en]
#   add = "Add the current tab"
#   [ja]
#   add = "いまのタブを足す"
#
# logic は t(:add) と鍵で書く。どの字になるかは殻が Services.locale で決める。
def read_strings(dir)
  out = {}
  Dir.glob(File.join(dir, "src", "*", "strings.toml")).each do |path|
    locale = nil
    File.readlines(path).each do |line|
      if (m = line.match(/^\s*\[([A-Za-z][A-Za-z0-9-]*)\]\s*$/))
        locale = m[1]
        out[locale] ||= {}
      elsif locale && (m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*"(.*)"\s*$/))
        out[locale][m[1]] = m[2]
      end
    end
  end
  out
end

def read_drop_toml(dir)
  toml = File.read(File.join(dir, "drop.toml"))
  d = {
    dir: dir,
    uuid: toml[/^uuid\s*=\s*"([^"]+)"/, 1],
    name: toml[/^name\s*=\s*"([^"]+)"/, 1],
    note: toml[/^note\s*=\s*"([^"]*)"/, 1],
    actors: toml[/^actors\s*=\s*\[(.*)\]/, 1].to_s.scan(/"([^"]+)"/).flatten,
    lib: toml.match?(/^lib\s*=\s*true/),
    version: toml[/^version\s*=\s*"([^"]+)"/, 1],
    # [deps]: 札 = "uuid"。版は書かない(registry の木にある、その uuid の drop の version で固定する)
    deps: toml[/^\[deps\]\s*\n((?:(?!\[).*\n?)*)/, 1].to_s.scan(/^\s*([a-z0-9][a-z0-9._-]*)\s*=\s*"([^"]+)"/),
    # [actor]: actor.ts を書かない drop(logic も actor も Tsubaki)の meta。
    # id / namespace / version / run_at と matches(配列)。build.ts が標準の actor.ts を書く。
    # web_frame = true は「view に <browser> を書ける」宣言(入れる人の画面に出る)
    actor: (lambda do
      section = toml[/^\[actor\]\s*\n((?:(?!\[).*\n?)*)/, 1].to_s
      a = {}
      section.scan(/^\s*([a-z_]+)\s*=\s*"([^"]*)"/) { |k, v| a[k] = v }
      section.scan(/^\s*([a-z_]+)\s*=\s*\[([^\]]*)\]/) { |k, v| a[k] = v.scan(/"([^"]*)"/).flatten }
      section.scan(/^\s*([a-z_]+)\s*=\s*(true|false)\s*$/) { |k, v| a[k] = (v == "true") }
      a.empty? ? nil : a
    end).call,
    # [permissions]: この drop が、殻に何を許してもらうか。abi/v1.json が表で、
# 書かなかったものはできない。入れる人の画面に出るのは、ここの行。
permissions: (lambda do
  section = toml[/^\[permissions\]\s*\n((?:(?!\[).*\n?)*)/, 1].to_s
  pm = {}
  section.scan(/^\s*([a-z_]+)\s*=\s*\[([^\]]*)\]/) { |k, v| pm[k] = v.scan(/"([^"]*)"/).flatten }
  section.scan(/^\s*([a-z_]+)\s*=\s*(true|false)\s*$/) { |k, v| pm[k] = (v == "true") }
  # 段のある permission(tabs = "read")。段は一つの字で書く
  section.scan(/^\s*([a-z_]+)\s*=\s*"([^"]*)"\s*$/) { |k, v| pm[k] = v }
  # 読めなかった行は、**黙って落とさない**。宣言が一行消えると、入れる人の画面から
  # その行が消えたまま、drop のほうは動いているつもりになる(実際に一度そうなった)
  # 並びは何行に渡っていてもいいので、先に一行に畳んでから見る
  section.gsub(/\[[^\]]*\]/m, "[]").each_line do |line|
    next if line.strip.empty? || line.strip.start_with?("#")
    key = line[/^\s*([a-z_]+)\s*=/, 1]
    abort "#{dir}/drop.toml: [permissions] の読めない行: #{line.strip}" if key.nil? || !pm.key?(key)
  end
  pm
end).call,
# [compat]: 札 = "範囲"(Julia と同じ読みかた。scripts/compat.rb)。無ければ何でもよい
    compat: toml[/^\[compat\]\s*\n((?:(?!\[).*\n?)*)/, 1].to_s.scan(/^\s*([a-z0-9][a-z0-9._-]*)\s*=\s*"([^"]+)"/).to_h,
    # versions.toml: 判が押された版の台帳(sign job が ledger/versions に積む)
    versions: Compat.read_versions(File.join(dir, "versions.toml")),
    # deps.toml / compat.toml: その版が「誰に依存し、どこまで許す」と言っていたか。
    # 木のいまの drop.toml は「いまの版」の約束でしかないので、古い版が選ばれたときは
    # こちらで解く(Julia の registry の Deps.toml / Compat.toml と同じ絵)
    deps_by_version: Compat.read_sections(File.join(dir, "deps.toml")),
    compat_by_version: Compat.read_sections(File.join(dir, "compat.toml")),
    has_lib: File.file?(File.join(dir, "src", "lib", "index.ts")),
    has_wasm: File.directory?(File.join(dir, "src", "wasm")),
    # src/ops/*.tsubaki: lib なら「使う drop の logic に先に読ませる言葉」(std.tsubaki)
    has_ops: File.directory?(File.join(dir, "src", "ops")),
  }
  d[:compat].each do |n, spec|
    Compat.parse(spec)
  rescue ArgumentError => e
    abort "#{dir}/drop.toml: [compat] #{n} = #{spec.inspect} が読めない(#{e.message})"
  end
  d[:strings] = read_strings(dir)
  check_permissions(dir, d)
abort "#{dir}/drop.toml: uuid が無い(uuidgen で一つ振る)" unless d[:uuid]
  abort "#{dir}/drop.toml: name が無い" unless d[:name]
  abort "name と dir が違う(#{d[:name]} / #{File.basename(dir)})" unless File.basename(dir) == d[:name]
  if d[:lib]
    abort "#{dir}/drop.toml: lib には version が要る(1.0.0 の形)" unless d[:version]&.match?(/\A\d+\.\d+\.\d+\z/)
    abort "#{dir}: lib は src/lib/index.ts か src/wasm/ のどちらかが要る" unless d[:has_lib] || d[:has_wasm]
  else
    abort "#{dir}/drop.toml: actors が無い" if d[:actors].empty?
  end
  d
end

drop = read_drop_toml(dir)
uuid, name, note = drop[:uuid], drop[:name], drop[:note]
actors = drop[:lib] ? ["lib"] : drop[:actors]

# [deps] を registry の木で解決する: 札 → drops/*/drop.toml の uuid が同じもの。
# 版は「台帳(versions.toml、yanked を除く)∪ 木のいまの版」のうち、[compat] を全部満たす最高のもの(Julia の resolver の絵。
# compat は木のいまの drop.toml のものを使う。版ごとの compat は持たない)。umbrella の中身まで平らに、依存される順。
by_uuid = Dir.glob(File.join(root, "drops", "*", "drop.toml")).map { |t| File.dirname(t) }.reject { |d| File.basename(d).start_with?("_") }
  .map { |d| read_drop_toml(d) }.to_h { |d| [d[:uuid], d] }
# 版を選ぶと、その版の約束(deps / compat)で解き直す必要がある: 選ばれたのが木のいまの
# 版でなければ、いまの drop.toml ではなく台帳の deps.toml / compat.toml が正。選び直しが
# 落ち着くまで繰り返す(この registry の木は浅いので、たいてい一度で決まる)。
facts = lambda do |d, version|
  next { name: d[:name], deps: d[:deps], compat: d[:compat] } if version.nil? || version == d[:version]
  recorded = d[:deps_by_version][version]
  next nil if recorded.nil? && !d[:deps].empty?
  { name: "#{d[:name]} #{version}", deps: (recorded || {}).to_a, compat: d[:compat_by_version][version] || {} }
end
chosen = {}
order = nil
wants = nil
9.times do |round|
  order = [] # 依存される順
  wants = Hash.new { |h, k| h[k] = [] } # uuid => [[誰が, 範囲]]
  walk = lambda do |dep_name, dep_uuid, from|
    d = by_uuid[dep_uuid] or abort "#{from[:name]}: dep #{dep_name} = #{dep_uuid} が registry に無い"
    abort "#{from[:name]}: dep #{dep_name} の uuid #{dep_uuid} は #{d[:name]} のもの(札が違う)" unless d[:name] == dep_name
    abort "#{from[:name]}: dep #{dep_name} は lib ではない" unless d[:lib]
    wants[dep_uuid] << [from[:name], from[:compat][dep_name]] if from[:compat][dep_name]
    next if order.include?(dep_uuid)
    f = facts.call(d, chosen[dep_uuid]) or abort "#{d[:name]} #{chosen[dep_uuid]}: その版が何に依存していたかが台帳に無い" \
      "(#{d[:dir]}/deps.toml)。その版は deps を覚える前のもの。使うなら版を上げて組み直して"
    f[:deps].each { |n, u| walk.call(n, u, f) }
    order << dep_uuid
  end
  drop[:deps].each { |n, u| walk.call(n, u, drop) }
  picks = order.to_h do |u|
    d = by_uuid[u]
    candidates = (d[:versions].reject { |_, v| v["yanked"] }.keys + [d[:version]]).uniq
    specs = wants[u].map(&:last)
    pick = Compat.pick(candidates, specs) or abort "#{d[:name]}: #{candidates.join(", ")} のどれも " \
      "#{wants[u].map { |w, sp| "#{w} の #{sp.inspect}" }.join(" と ")} を満たさない"
    [u, pick]
  end
  break if picks == chosen
  chosen = picks
  abort "deps の解決が落ち着かない(#{chosen.map { |u, v| "#{by_uuid[u][:name]} #{v}" }.join(", ")})" if round == 8
end
resolved = order.map do |u|
  d = by_uuid[u]
  { name: d[:name], uuid: d[:uuid], version: chosen[u], lib: d[:has_lib], wasm: d[:has_wasm], ops: d[:has_ops], dir: d[:dir],
    note: wants[u].empty? ? "" : " (#{wants[u].map { |w, sp| "#{w}: #{sp}" }.join(", ")})" }
end
puts "deps: #{resolved.map { |r| "#{r[:name]} #{r[:version]}#{r[:note]}" }.join(", ")}" unless resolved.empty?

# 1. _stage/<name>/ に、tooling の道具と drop の src を並べる
stage = File.join(root, "_stage", name)
# node_modules だけは残す。stage ごと消すと `deno install` が毎回 33MB を
# 置き直して、一周が 1.7 秒から 5 秒になる(手元の輪 scripts/dev.rb がそれだけ遅くなる)。
# 中身は deno.lock が決めているので、残しても古いものが混ざることは無い(--frozen が見る)
nm = File.join(stage, "node_modules")
parked = File.join(root, "_stage", ".node_modules-#{name}")
FileUtils.rm_rf(parked)
File.rename(nm, parked) if File.directory?(nm)
FileUtils.rm_rf(stage)
FileUtils.mkdir_p(stage)
File.rename(parked, nm) if File.directory?(parked)
# tsubakic は ops/*.tsubaki を .tsb に畳む道具(走らせる側は parser を持たない)。
# ビルドのときにだけ動くので xpi には入らない -- stage に置いて build.ts が呼ぶ。
%w[build.ts _shared tsubakic tsdown.actor.config.ts tsdown.content.config.ts tsdown.lib.config.ts deno.json deno.lock tsconfig.json].each do |f|
  FileUtils.cp_r(File.join(root, "tooling/webext-actors", f), stage)
end
# 殻が読む表。build.ts はここから読む(木のほうは drops/std-actor/src/abi.json、
# abi/v1.json への symlink -- 殻の source が `../abi.json` で読むので、手元でもそのまま開ける)。
FileUtils.cp(ABI_PATH, File.join(stage, "abi.json"))

if drop[:lib]
  FileUtils.cp_r(File.join(dir, "src", "lib"), File.join(stage, "lib")) if drop[:has_lib]
  FileUtils.cp_r(File.join(dir, "src", "wasm"), File.join(stage, "wasm")) if drop[:has_wasm]
  FileUtils.cp_r(File.join(dir, "src", "ops"), File.join(stage, "ops")) if drop[:has_ops]
else
  # 絵(icon.png / shots/)は drop に一つぶん。stage の root に置くと build-drop.rb が見る
  FileUtils.cp(File.join(dir, "icon.png"), File.join(stage, "icon.png")) if File.file?(File.join(dir, "icon.png"))
  FileUtils.cp_r(File.join(dir, "shots"), File.join(stage, "shots")) if File.directory?(File.join(dir, "shots"))
  actors.each do |a|
    src = File.join(dir, "src", a)
    # actor.ts が無いなら、actor も Tsubaki で書かれた drop: ops/*.tsubaki と
    # drop.toml の [actor] が要る(標準の actor.ts は build.ts が stage に書く)
    unless File.file?(File.join(src, "actor.ts"))
      abort "#{src}/actor.ts が無い(actor を Tsubaki で書くなら #{src}/ops/*.tsubaki を置いて)" unless
        Dir.glob(File.join(src, "ops", "*.tsubaki")).any?
      abort "#{dir}/drop.toml: actor.ts が無い drop には [actor](id / namespace / version / matches)が要る" unless drop[:actor]
    end
    FileUtils.cp_r(src, File.join(stage, a))
  end
end

# drop.json: build.ts と build-drop.rb が読む(この drop と、解決した deps)
File.write(File.join(stage, "drop.json"), JSON.pretty_generate({
  name: name, uuid: uuid, version: drop[:version], lib: drop[:lib], actor: drop[:actor],
  permissions: drop[:permissions], strings: drop[:strings],
  deps: resolved.map { |r| r.reject { |k, _| k == :dir || k == :note } },
}) + "\n")

# deps を **package として** _deps/<name>/ に並べる。
#
# 前はここで deno.json の imports に一行ずつ足していた。それだと名前を引けるのは
# deno だけで、束ねる側(rolldown)は別に alias と external を持つことになる ──
# 同じことが三か所に書かれて、しかも**親側の config にだけ無かった**。
# `Could not resolve 'std-actor'` の警告はそれで、いまは tree-shake で消えているから
# 当たっていないだけ。親が本当に lib を使った日には、bare な import が actor.mjs に
# 出て、親プロセスで転ぶ(親には殻を差し込む場所が無い)。
#
# なので npm と同じ形にする: dep に package.json(name / version / exports)を付け、
# stage の package.json が `file:` で指して、`deno install` が node_modules に
# symlink を張る。あとは**誰でも同じ規則で名前を引ける** -- deno も、rolldown も、
# 親側も content 側も。external は「実行時にどこから来るか」の話なので、そのまま残る。
deno_json = JSON.parse(File.read(File.join(stage, "deno.json")))
# 名前はここでは要らない。stage は誰からも import されないのに、名前があって exports が
# 無いと deno が毎回「"exports" field should be specified」と言う(前からあった四行)
deno_json.delete("name")

unless resolved.empty?
  # node_modules をこちらで作る(file: の dep は manual でしか通らない)
  deno_json["nodeModulesDir"] = "manual"
  pkg_deps = {}
  resolved.each do |r|
    # dep の ops(std.tsubaki)は、使う側の _dist/<actor>/ops/<dep>/ へ写される(build.ts)
    if r[:ops]
      FileUtils.mkdir_p(File.join(stage, "_deps", r[:name]))
      FileUtils.cp_r(File.join(r[:dir], "src", "ops"), File.join(stage, "_deps", r[:name], "ops"))
    end
    next unless r[:lib]
    dep_dir = File.join(stage, "_deps", r[:name])
    FileUtils.mkdir_p(dep_dir)
    FileUtils.cp_r(File.join(r[:dir], "src", "lib"), File.join(dep_dir, "lib"))
    # その package が `../_shared/…` を読むなら、それも package の中に。
    # 名前で引けるようになっても、package が自分の外を指していたら読めない
    if Dir.glob(File.join(dep_dir, "lib", "*.ts")).any? { |f| File.read(f).include?("../_shared/") }
      FileUtils.cp_r(File.join(stage, "_shared"), File.join(dep_dir, "_shared"))
    end
    exports = { "." => "./lib/index.ts" }
    exports["./jsx-runtime"] = "./lib/jsx-runtime.ts" if File.file?(File.join(r[:dir], "src", "lib", "jsx-runtime.ts"))
    File.write(File.join(dep_dir, "package.json"), JSON.pretty_generate({
      name: r[:name], version: r[:version], type: "module", exports: exports,
    }) + "\n")
    # 殻が守っている表は、**それを読む package の中に**置く。lib の source は
    # `../abi.json` で読むので、その package の root に一枚あればいい
    # (その drop 自身を組むときは stage の root にある、同じ一枚)
    FileUtils.cp(ABI_PATH, File.join(dep_dir, "abi.json")) if
      Dir.glob(File.join(dep_dir, "lib", "*.ts")).any? { |f| File.read(f).include?(%(from "../abi.json")) }
    pkg_deps[r[:name]] = "file:./_deps/#{r[:name]}"
  end
  # npm と同じ宣言。node_modules に居るだけでは足りない(deno も rolldown も、
  # 「依存だと書いてあるもの」しか名前で引かない)
  File.write(File.join(stage, "package.json"), JSON.pretty_generate({
    name: "@nora/stage", private: true, type: "module", dependencies: pkg_deps,
  }) + "\n") unless pkg_deps.empty?
  # JSX は dep のものを使う(preact を drop に同梱しないため)。jsx-runtime.ts を持つ dep のうち、いちばん後(直接の dep)
  jsx = resolved.reverse.find { |r| File.file?(File.join(r[:dir], "src", "lib", "jsx-runtime.ts")) }
  if jsx
    deno_json["compilerOptions"]["jsxImportSource"] = jsx[:name]
    tsconfig = JSON.parse(File.read(File.join(stage, "tsconfig.json")))
    tsconfig["compilerOptions"]["jsxImportSource"] = jsx[:name]
    File.write(File.join(stage, "tsconfig.json"), JSON.pretty_generate(tsconfig) + "\n")
    puts "jsx: #{jsx[:name]}"
  end
end
File.write(File.join(stage, "deno.json"), JSON.pretty_generate(deno_json) + "\n")

# 2. stage の中で build する
Dir.chdir(stage) do
  # deno install --frozen:
  #   deno.json の imports(tsdown、birpc、@std/path)とその依存を、deno.lock の版と integrity のとおりに取ってくる。
  #   lock に無いもの・hash が違うものが来たら止まる(= vendor と同じ保証。binary は repo に積まない)
  system("mise", "exec", "--", "deno", "install", "-q", "--frozen") or abort "deno install failed (lock と違う? tooling/webext-actors/deno.lock)"

  # deno task build(= build.ts):
  #   stage の下の dir(= actor)ごとに actor.ts を読んで、_dist/<actor>/ に
  #   manifest.json / schema.json / api.js / background.js を生成し、tsdown で actor.mjs(親)と content.js(ページ側)を
  #   minify なしで束ねる。詳しくは docs/BUILD.md の 2
  system("mise", "exec", "--", "deno", "task", "build") or abort "webext-actors build failed"
end

# 3. build-drop.rb(scripts/build-drop.rb):
#   _dist/<actor>/ を xpi に固める。xpi = ただの zip(拡張子が違うだけ。unzip で開ける)。
#   版を <meta.version>.<commit の分> に、api.js の import 先を resource://<alias>/ に、
#   source/ を同梱し、deno check と minify 禁止の門を通し、mtime と権限を揃えて TZ=UTC で zip。manifest.json に sha256。
#   BUILD_* は registry 向けの置き場(noraneko の testbed と同じ script を、path だけ差し替えて使う)。docs/BUILD.md の 3〜6
env = {
  "BUILD_ROOT" => root, # git の repo(commit の時刻と、manifest の source.repo / commit)
  "BUILD_ACTORS" => stage, # _dist/ と source/ の元
  "BUILD_OUT" => File.join(root, "_build"), # _build/<name>/ に出す
  "BUILD_SOURCE_PATH" => "#{dir}/src", # manifest の source.path
}
env["DROP_DEV"] = "1" if dev # 版に四つ目を足す(build-drop.rb の DEV_STAMP)

args = ["mise", "exec", "--", "ruby", File.join(root, "scripts/build-drop.rb"), "--uuid", uuid, "--name", name]
args += ["--note", note] if note && !note.empty?
system(env, *args, *actors) or abort "build-drop failed"

# 台帳と照らす: 判が押された版を、中身を変えて組み直してはいけない(Julia と同じ。版を上げる)。
# commit が違っても、その commit から drop の src / drop.toml に差分が無ければ同じもの(台帳の PR や、tooling を直しての置き直し)
# --dev で組んだものは、この門を通らない ── 版に四つ目が付いていて、判が押された版
# そのものではないし、配りもしないから。それでも黙らない(出すときに効く話なので)。
gate = dev ? ->(msg) { warn "--dev: #{msg}" } : ->(msg) { abort msg }
built = JSON.parse(File.read(File.join(root, "_build", name, "manifest.json")))
built_deps = (built["deps"] || []).map { |d| "#{d["name"]} #{d["version"]}" }.join(", ")
built["entries"].each do |e|
  semver = e["version"][/\A\d+\.\d+\.\d+/]
  v = drop[:versions][semver] or next
  next if v["commit"] == built.dig("source", "commit")
  # 「違う」と「見えない」は別のこと: 浅い clone だと判が押された commit が手元に無くて、
  # git diff は変わっていなくても失敗する(CI の checkout が深さ 2 だった頃、これで止まった)
  known = system("git", "-C", root, "cat-file", "-e", "#{v["commit"]}^{commit}", err: File::NULL, out: File::NULL)
  unless known
    warn "#{name} #{semver}: 判が押された commit #{v["commit"].to_s[0, 10]} が手元に無いので、src を照らせない(浅い clone?)"
    next
  end
  same = system("git", "-C", root, "diff", "--quiet", v["commit"].to_s, "--", "#{dir}/src", "#{dir}/drop.toml", err: File::NULL)
  gate.call("#{name} #{semver} は #{v["commit"].to_s[0, 10]} でもう判が押されていて、そこから src が変わっている(versions.toml)。版を上げて") unless same
  # src が一文字も変わっていなくても、足元が変われば別のものになる: deps の版は
  # 「台帳 ∪ 木」からそのとき解決されるので、std が上がっただけで中身が変わる。
  # 判を押したときに何を連れていたかを台帳が覚えているなら、それも照らす
  # (古い entry には deps が無い。その版については、何も言えないので黙る)。
  # 照らすのは顔ぶれで、書きかたではない(", " と "," の違いで止めない)
  faces = ->(text) { text.to_s.split(",").map(&:strip).reject(&:empty?).sort }
  next if v["deps"].nil? || v["deps"].empty? || faces.call(v["deps"]) == faces.call(built_deps)
  gate.call("#{name} #{semver} は #{v["commit"].to_s[0, 10]} で判が押されたとき deps が「#{faces.call(v["deps"]).join(", ")}」だった" \
    "(いまは「#{faces.call(built_deps).join(", ")}」)。src は同じでも配るものが変わる。版を上げて")
end

# 組んだ logic を、**配る wasm そのもの**で一度起こす。browser を建てずに
# 「この runtime で、この drop が本当に起きるか」が分かる。runtime を差し替えた
# ときに、いちばん効く門(前は実機で初めて分かった)。
# 読む順に並べた .tsb。deps の言葉(std)が先、この drop 自身のがあと -- 実機の
# worker が読むのと同じ順。deps のぶんは、入れる人には lib の xpi から届く。
# ここ(_dist の外)にあるのは、手元で起こしてみるためのもの。
sheets = resolved.select { |r| r[:ops] }.map { |r| File.join(stage, "_deps", r[:name], "ops.tsb") }
  .select { |f| File.file?(f) }
own_tsb = Dir.glob(File.join(stage, "_dist", "*", "ops.tsb")).first
sheets << own_tsb if own_tsb
if sheets.any?
  # runtime は dep が連れてくる(std)。lib 自身が wasm を持つなら、それが runtime
  # (build.ts の runtimeBase と同じ見かた)
  runtime = resolved.find { |r| r[:wasm] }
  wasm = Dir.glob(File.join(runtime ? runtime[:dir] : dir, "src", "wasm", "*.wasm")).first
  if wasm.nil?
    warn "#{name}: .tsb はあるのに runtime の wasm が見つからない(smoke を飛ばす)"
  else
    # 殻を着せた drop([actor] がある)は setup() を持っている。自分の actor.ts を
    # 書く drop(newtab-hello のような)は door の名前を知らないので、起こすところまで。
    door = drop[:actor] ? ["setup"] : []
    cmd = ["node", File.join(root, "scripts/run-ops.cjs"), wasm, *sheets, *door]
    ok = system(*cmd, out: File::NULL, err: File::NULL)
    abort "#{name}: 畳んだ logic が、配る wasm で起きない(#{cmd.join(" ")} で見られる)" unless ok
    puts "smoke: #{door.empty? ? "起きた" : "setup() が答えた"}(#{File.basename(wasm)})"

    # 宣言([permissions])と、この drop が実際にしていることを突き合わせる。
    # 宣言は書いただけでは嘘になれて、殻が断るのは実行時 -- 出したあとになる。
    # 「足りない」も「使っていない」も、ここで出す前に言う。
    if drop[:actor]
      ok = system("ruby", File.join(root, "scripts/check-drop.rb"), dir, *sheets)
      abort "#{name}: 宣言と、していることが合っていない(上を見て drop.toml の [permissions] を直す)" unless ok
    end

    # 記録した答えと、いまの答え。振る舞いが変わっていたら、変わったと言う
    # (合わせるためではなく、気づくためのもの)。
    ok = system("ruby", File.join(root, "scripts/drop-test.rb"), dir, *sheets)
    abort "#{name}: golden と違う答えが出ている" unless ok

    # style の CSS(殻が出す字)・属性・イベントの名前。golden の形が変わっても(`Dict` を `div((…), kids)` に
    # 書き換えても)、これが同じなら、見た目は同じ。基準(tests/css.snapshot)がある drop だけ。
    # 殻が CSS の名前の綴りの間違いを見つけたときも、ここで落ちる。
    snap = File.join(dir, "tests", "css.snapshot")
    golden = Dir.glob(File.join(dir, "tests", "*.out")).min
    if File.exist?(snap) && golden
      ok = system("mise", "exec", "--", "deno", "run", "-A", File.join(root, "scripts/css-snapshot.ts"), golden, "--check")
      abort "#{name}: 殻が出す CSS が、基準(tests/css.snapshot)と違う。意図した変更なら、" \
            "deno run -A scripts/css-snapshot.ts #{golden} --record で取り直す" unless ok
    end
  end
end

puts "→ #{File.join(root, "_build", name)}"
