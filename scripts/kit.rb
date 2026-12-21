#!/usr/bin/env ruby
# SPDX-License-Identifier: MPL-2.0
#
# kit: drop を作る道具を、noraneko の kit/ から版で借りる(noraneko の docs/decisions/0006)。
#
#   ruby scripts/kit.rb check           # 写しが kit.lock の commit と同じか。違えば 1(CI が回す)
#   ruby scripts/kit.rb pull [<commit>] # その commit(省略なら kit.lock のまま)の kit を写し、kit.lock を書き換える
#
# 写すものと写し先は、その commit の kit/vendor.json が決める。dir は中身を丸ごと見比べ、
# kit.lock の keep に書いたもの(registry の試験など)は数えない。
# build は今までどおり registry の中だけで閉じる。外を読むのは、ここだけ。
require "digest"
require "fileutils"
require "json"
require "open3"
require "tmpdir"

ROOT = File.expand_path("..", __dir__)
LOCK = File.join(ROOT, "kit.lock")

# kit.lock は小さな TOML。読むのは三つの鍵だけなので、Ruby の標準だけで読む
def read_lock
  text = File.read(LOCK, encoding: "UTF-8")
  get = ->(key) { text[/^#{key}\s*=\s*(.+?)\s*(?:#.*)?$/, 1] or abort "kit.lock: #{key} が無い" }
  { repo: JSON.parse(get.("repo")), commit: JSON.parse(get.("commit")), keep: JSON.parse(get.("keep")) }
end

def write_commit(commit)
  text = File.read(LOCK, encoding: "UTF-8")
  File.write(LOCK, text.sub(/^commit\s*=.*$/, "commit = #{commit.to_json}"))
end

# repo の commit をまるごと落として展開し、その root を返す(codeload は公開 repo なら鍵が要らない)
def fetch(repo, commit, dir)
  abort "commit は 40 桁の hex で: #{commit}" unless commit.match?(/\A\h{40}\z/)
  abort "repo の形が変: #{repo}" unless repo.match?(%r{\A[\w.-]+/[\w.-]+\z})
  tgz = File.join(dir, "kit.tgz")
  url = "https://codeload.github.com/#{repo}/tar.gz/#{commit}"
  _, err, st = Open3.capture3("curl", "-fsSL", "--retry", "3", "-o", tgz, url)
  abort "落とせなかった: #{url}\n#{err}" unless st.success?
  out = File.join(dir, "src")
  FileUtils.mkdir_p(out)
  system("tar", "-xzf", tgz, "-C", out, "--strip-components=1") or abort "tar に失敗"
  out
end

def files_under(base)
  return [] unless File.directory?(base)
  Dir.glob("**/*", File::FNM_DOTMATCH, base: base)
     .reject { |f| File.directory?(File.join(base, f)) || f.split("/").include?(".") || f.split("/").include?("..") }
     .sort
end

# vendor.json の地図から、[noraneko の path, registry の path] の組を全部
def pairs(src, keep)
  map = JSON.parse(File.read(File.join(src, "kit", "vendor.json"), encoding: "UTF-8"))
  map.fetch("files").flat_map do |e|
    from = e.fetch("from")
    to = e.fetch("to")
    [from, to].each { |p| abort "vendor.json の path が変: #{p}" if p.start_with?("/") || p.split("/").include?("..") }
    if e["dir"]
      kit = files_under(File.join(src, from)).map { |f| [File.join(from, f), File.join(to, f)] }
      ours = files_under(File.join(ROOT, to)).map { |f| File.join(to, f) }
                                              .reject { |p| keep.any? { |k| p == k || p.start_with?("#{k}/") } }
      extra = ours - kit.map(&:last)
      kit + extra.map { |p| [nil, p] } # kit から消えたもの(写すなら消す)
    else
      [[from, to]]
    end
  end
end

def compare(src, keep)
  pairs(src, keep).filter_map do |from, to|
    dst = File.join(ROOT, to)
    if from.nil?
      [:extra, to]
    elsif !File.file?(dst)
      [:missing, to]
    elsif Digest::SHA256.file(File.join(src, from)) != Digest::SHA256.file(dst)
      [:differs, to]
    end
  end
end

cmd = ARGV.shift || "check"
lock = read_lock
case cmd
when "check"
  Dir.mktmpdir do |dir|
    src = fetch(lock[:repo], lock[:commit], dir)
    bad = compare(src, lock[:keep])
    if bad.empty?
      puts "kit: #{lock[:repo]}@#{lock[:commit][0, 10]} と同じ(#{pairs(src, lock[:keep]).size} 枚)"
    else
      bad.each { |why, p| puts "  #{why}: #{p}" }
      puts "kit: 写しが #{lock[:repo]}@#{lock[:commit][0, 10]} と違う。道具は noraneko の kit/ で直し、`ruby scripts/kit.rb pull <commit>` で写す"
      exit 1
    end
  end
when "pull"
  commit = ARGV.shift || lock[:commit]
  Dir.mktmpdir do |dir|
    src = fetch(lock[:repo], commit, dir)
    pairs(src, lock[:keep]).each do |from, to|
      dst = File.join(ROOT, to)
      if from.nil?
        FileUtils.rm_f(dst)
        puts "  消した: #{to}"
      else
        FileUtils.mkdir_p(File.dirname(dst))
        FileUtils.cp(File.join(src, from), dst)
      end
    end
    write_commit(commit)
    puts "kit: #{lock[:repo]}@#{commit[0, 10]} を写した。git diff で確かめて PR に"
  end
else
  abort "usage: kit.rb check | pull [<commit>]"
end
