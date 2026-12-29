#!/usr/bin/env bash
# Offline regression for the fork's supplemental probes and mail overlay.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
export IPQA_HOME="$fixture"
mkdir -p "$IPQA_HOME/data"
eval "$(sed -n '/^merge_custom_media_into_report()/,/^}/p; /^merge_custom_mail_into_report()/,/^}/p' "$root/ipqa.sh")"
# No external calls. Only the two missing or failed results should be probed.
detect_one_claude() {
    echo "Claude-$1" >> "$fixture/calls"
    printf '{"Status":"解锁","Region":"US","Type":"原生"}\n'
}
detect_one_netflix() {
    echo "Netflix-$1" >> "$fixture/calls"
    printf '{"Status":"解锁","Region":"US","Type":"原生"}\n'
}
detect_one_gemini() { echo unexpected >> "$fixture/calls"; }
dig() { :; }
for family in 4 6; do
    file="$fixture/report-$family.json"
    jq -n '{
      Head:{IP:"192.0.2.1"}, Mail:{DNSBlacklist:{listed:0}},
      Media:(
        ["TikTok","DisneyPlus","Netflix","Youtube","AmazonPrimeVideo","HBOMax","iQiyi",
         "ChatGPT","Claude","Gemini","MetaAI","Grok","Reddit","Wikipedia"]
        | map({key: ., value:{Status:"Yes",Region:"JP",Type:"DNS"}}) | from_entries
      )
    } | .Media.Gemini.Status="无IPv6" | .Media.ChatGPT.Status="需验证"
      | .Media.Wikipedia.Status="只读" | .Media.Reddit.Status="未解锁"' > "$file"
    cp "$file" "$file.before"
    : > "$fixture/calls"
    merge_custom_media_into_report "$file" "$family"
    cmp "$file" "$file.before"
    [[ ! -s "$fixture/calls" ]]
    jq 'del(.Media.Claude) | .Media.Netflix.Status="失败"' "$file.before" > "$file"
    IPQA_DISABLE_CUSTOM_MEDIA=true merge_custom_media_into_report "$file" "$family"
    [[ ! -s "$fixture/calls" ]]
    merge_custom_media_into_report "$file" "$family"
    [[ $(wc -l < "$fixture/calls") -eq 2 ]]
    grep -qx "Netflix-$family" "$fixture/calls"
    grep -qx "Claude-$family" "$fixture/calls"
    jq -e --slurpfile before "$file.before" '
       (.Media | length) == 14 and .Media.Claude.Region == "US"
       and .Media.Netflix == {Status:"解锁",Region:"JP",Type:"DNS"}
       and (del(.Media.Claude,.Media.Netflix) == ($before[0] | del(.Media.Claude,.Media.Netflix)))
    ' "$file" >/dev/null
    IPQA_DISABLE_CUSTOM_MEDIA=true merge_custom_mail_into_report "$file" "$family"
    jq -e '(.Mail.DNSBlacklist.listed == 0) and (.Mail.Port25 == false)
           and (.Mail | length == 14) and (.Media | length == 14)' "$file" >/dev/null
done
# A missing local tool must not overwrite valid native mail observations.
for missing_tool in dig nc timeout; do
    file="$fixture/missing-$missing_tool.json"
    jq '.Mail.Port25=true | .Mail.Gmail=true' "$fixture/report-4.json" > "$file"
    cp "$file" "$file.before"
    (
        command() {
            if [[ "${1:-}" == -v && "${2:-}" == "$missing_tool" ]]; then
                return 1
            fi
            builtin command "$@"
        }
        merge_custom_mail_into_report "$file" 4
    )
    cmp "$file" "$file.before"
done

# Successful DNS and SMTP probes exercise every mailbox and both families.
dig() {
    if [[ "$*" == *MX* ]]; then
        printf '10 mx.fixture.test.\n'
    elif [[ "$*" == *AAAA* ]]; then
        printf '2001:db8::2\n'
    else
        printf '192.0.2.2\n'
    fi
}
timeout() { shift; "$@"; }
nc() {
    printf '%s\n' "$*" >> "$fixture/smtp-calls"
    printf '220 fixture ESMTP ready\n'
}
for family in 4 6; do
    file="$fixture/smtp-$family.json"
    src_ip=192.0.2.1
    [[ "$family" == 6 ]] && src_ip=2001:db8::1
    jq --arg ip "$src_ip" '.Head.IP=$ip' "$fixture/report-4.json" > "$file"
    : > "$fixture/smtp-calls"
    merge_custom_mail_into_report "$file" "$family"
    jq -e '.Mail.DNSBlacklist.listed == 0 and .Mail.Port25 == true
        and ([.Mail | del(.DNSBlacklist) | .[]] | length == 13 and all(. == true))' "$file" >/dev/null
    [[ $(wc -l < "$fixture/smtp-calls") -eq 13 ]]
    grep -q -- "-s $src_ip" "$fixture/smtp-calls"
done

# The installer requests every supplemental mail dependency on minimal hosts.
(
    has_cmd() { [[ "$1" == apt-get ]]; }
    pkg_install() { printf '%s\n' "$@" > "$fixture/packages"; }
    eval "$(sed -n '/^needed_pkgs=()/,/^# 重新核验必要与推荐依赖/p' "$root/install.sh")"
    grep -qx netcat-openbsd "$fixture/packages"
    grep -qx coreutils "$fixture/packages"
    grep -qx dnsutils "$fixture/packages"
)

echo "Supplemental media and mail checks passed"
