<?php
declare(strict_types=1);

/*
 * Drives an AdHub admin over HTTP for end-to-end tests of the app.
 *
 *   php tool/e2e/adhub_admin.php --base=URL --cred=FILE <command> [args]
 *
 * cred file: "user: admin\npass: ...". Commands (each publishes a new version):
 *   settings ttl=60 initial_points=int:10 daily_free_points=int:7 ...
 *   maintenance on "vi message" "en message" | maintenance off
 *   version LATEST MIN            e.g. version 11 0  (optional) / version 12 11 (forced)
 *   ads on|off                    master ads switch
 *   stats                         prints today's DAU / installs / rewarded / interstitial
 *   show                          prints the live JSON
 */

$opt = [];
$args = [];
foreach (array_slice($argv, 1) as $a) {
    if (preg_match('/^--([a-z]+)=(.*)$/', $a, $m)) {
        $opt[$m[1]] = $m[2];
    } else {
        $args[] = $a;
    }
}
$base = rtrim($opt['base'] ?? '', '/');
$cred = (string) @file_get_contents($opt['cred'] ?? '');
preg_match('/user: (.*)/', $cred, $u);
preg_match('/pass: (.*)/', $cred, $p);
if ($base === '' || !$u || !$p || !$args) {
    fwrite(STDERR, "usage: --base=URL --cred=FILE <settings|maintenance|version|stats|show> ...\n");
    exit(2);
}
$jar = tempnam(sys_get_temp_dir(), 'ahjar');

function req(string $method, string $url, ?array $data = null): array
{
    global $jar;
    $ch = curl_init($url);
    curl_setopt_array($ch, [CURLOPT_CUSTOMREQUEST => $method, CURLOPT_RETURNTRANSFER => true, CURLOPT_COOKIEJAR => $jar, CURLOPT_COOKIEFILE => $jar, CURLOPT_HEADER => false]);
    if ($data !== null) {
        curl_setopt($ch, CURLOPT_POSTFIELDS, http_build_query($data));
    }
    $body = (string) curl_exec($ch);
    $code = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
    curl_close($ch);
    return [$code, $body];
}
function csrf(string $html): string
{
    preg_match('/name="_csrf" value="([^"]+)"/', $html, $m);
    return $m[1] ?? '';
}
function fail(string $msg): never
{
    fwrite(STDERR, "ERROR: $msg\n");
    exit(1);
}

[, $login] = req('GET', "$base/admin/login");
[$code] = req('POST', "$base/admin/login", ['_csrf' => csrf($login), 'username' => trim($u[1]), 'password' => trim($p[1])]);
if ($code !== 303) {
    fail("login failed ($code)");
}
[, $home] = req('GET', "$base/admin");
if (!preg_match('#/admin/platforms/(\d+)#', $home, $m)) {
    fail('no platform found');
}
$pid = $m[1];

function publish(string $note): void
{
    global $base, $pid;
    [, $page] = req('GET', "$base/admin/platforms/$pid?tab=publish");
    [$code] = req('POST', "$base/admin/platforms/$pid/publish", ['_csrf' => csrf($page), 'note' => $note]);
    if ($code !== 303) {
        fail("publish failed ($code)");
    }
    $json = json_decode((string) @file_get_contents("$base/cfg/luckyround/android.json"), true);
    echo 'published v' . ($json['version'] ?? '?') . " — $note\n";
}

$cmd = array_shift($args);
switch ($cmd) {
    case 'settings':
        [, $page] = req('GET', "$base/admin/platforms/$pid?tab=settings");
        preg_match_all('/name="kv_key\[(\d+)\]" value="([^"]*)"/', $page, $km, PREG_SET_ORDER);
        $rows = [];
        foreach ($km as $k) {
            if ($k[2] === '') {
                continue;
            }
            preg_match('/name="kv_type\[' . $k[1] . '\]".*?<option value="(\w+)" selected/s', $page, $tm);
            preg_match('/name="kv_value\[' . $k[1] . '\]" value="([^"]*)"/', $page, $vm);
            $rows[$k[2]] = [$tm[1] ?? 'string', html_entity_decode($vm[1] ?? '')];
        }
        preg_match('/name="ttl_sec" value="(\d+)"/', $page, $ttl);
        $ttlSec = $ttl[1] ?? '21600';
        foreach ($args as $a) {
            [$k, $v] = explode('=', $a, 2);
            if ($k === 'ttl') {
                $ttlSec = $v;
                continue;
            }
            [$type, $val] = str_contains($v, ':') ? explode(':', $v, 2) : ['string', $v];
            $rows[$k] = [$type, $val];
        }
        $form = ['_csrf' => csrf($page), 'ttl_sec' => $ttlSec, 'telemetry_enabled' => '1'];
        $i = 0;
        foreach ($rows as $k => [$type, $val]) {
            $form["kv_key[$i]"] = $k;
            $form["kv_type[$i]"] = $type;
            $form["kv_value[$i]"] = $val;
            $i++;
        }
        [$code] = req('POST', "$base/admin/platforms/$pid/settings", $form);
        if ($code !== 303) {
            fail("settings save failed ($code)");
        }
        publish('e2e: settings ' . implode(' ', $args));
        break;
    case 'maintenance':
        [, $page] = req('GET', "$base/admin/platforms/$pid?tab=maintenance");
        $on = ($args[0] ?? 'off') === 'on';
        $form = ['_csrf' => csrf($page), 'message_vi' => $args[1] ?? 'Đang bảo trì', 'message_en' => $args[2] ?? 'Under maintenance'];
        if ($on) {
            $form['enabled'] = '1';
        }
        [$code] = req('POST', "$base/admin/platforms/$pid/maintenance", $form);
        if ($code !== 303) {
            fail("maintenance save failed ($code)");
        }
        publish('e2e: maintenance ' . ($on ? 'on' : 'off'));
        break;
    case 'version':
        [, $page] = req('GET', "$base/admin/platforms/$pid?tab=version");
        $latest = $args[0] ?? '0';
        $min = $args[1] ?? '0';
        [$code] = req('POST', "$base/admin/platforms/$pid/version", [
            '_csrf' => csrf($page), 'latest_version_code' => $latest, 'latest_version_name' => '2.1.0', 'min_version_code' => $min,
            'notes_en' => 'New wheels and fixes', 'notes_vi' => 'Thêm vòng quay mới và sửa lỗi',
        ]);
        if ($code !== 303) {
            fail("version save failed ($code)");
        }
        publish("e2e: version latest=$latest min=$min");
        break;
    case 'ads':
        // ads on|off : master switch, keeps default caps and empty unit ids
        [, $page] = req('GET', "$base/admin/platforms/$pid?tab=ads");
        $form = ['_csrf' => csrf($page), 'rewarded_enabled' => '1', 'interstitial_enabled' => '1', 'rewarded_unit_id' => '', 'interstitial_unit_id' => '', 'app_open_unit_id' => '',
            'cap_interstitial_every_n_actions' => '3', 'cap_interstitial_min_interval_sec' => '60', 'cap_interstitial_max_per_day' => '10',
            'cap_interstitial_session_grace_sec' => '60', 'cap_interstitial_skip_first_day' => '1', 'cap_rewarded_max_per_day' => '20',
            'cap_app_open_min_interval_sec' => '14400', 'cap_app_open_max_per_day' => '3', 'cap_app_open_skip_first_session' => '1'];
        if (($args[0] ?? 'on') === 'on') {
            $form['master_enabled'] = '1';
        }
        [$code] = req('POST', "$base/admin/platforms/$pid/ads", $form);
        if ($code !== 303) {
            fail("ads save failed ($code)");
        }
        publish('e2e: ads ' . ($args[0] ?? 'on'));
        break;
    case 'stats':
        [, $page] = req('GET', "$base/admin/stats?range=7");
        $today = date('Y-m-d');
        preg_match('#<td>' . preg_quote($today, '#') . '</td><td class="num">([\d,]+)</td><td class="num">([\d,]+)</td>#', $page, $d);
        preg_match('#<td>Rewarded</td><td class="num">([\d,]+)</td><td class="num">([\d,]+)</td>#', $page, $rw);
        preg_match('#<td>Interstitial</td><td class="num">([\d,]+)</td><td class="num">([\d,]+)</td>#', $page, $it);
        echo json_encode(['day' => $today, 'dau' => $d[1] ?? '0', 'installs' => $d[2] ?? '0', 'rewarded_req' => $rw[1] ?? '0', 'rewarded_show' => $rw[2] ?? '0', 'interstitial_req' => $it[1] ?? '0', 'interstitial_show' => $it[2] ?? '0']) . "\n";
        break;
    case 'show':
        echo (string) @file_get_contents("$base/cfg/luckyround/android.json");
        break;
    default:
        fail("unknown command $cmd");
}
