"""Membuat folder android/ dan web/ dari templat resmi Flutter, lalu memasang izin, nama, ikon, dan layar pembuka."""
import json, pathlib, re, shutil, subprocess

root = pathlib.Path(__file__).resolve().parent.parent
subprocess.run(['flutter', 'create', '--platforms=android,web', '--org', 'id.wasteintelligence', '--project-name', 'waste_intelligence', '--no-pub', '.'], cwd=root, check=True)
NAME = 'Waste Intelligence'

m = root / 'android/app/src/main/AndroidManifest.xml'
s = m.read_text()
if 'android.permission.CAMERA' not in s:
    perms = ''.join(f'    <uses-permission android:name="android.permission.{p}"/>\n' for p in ['INTERNET', 'CAMERA', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION', 'FOREGROUND_SERVICE', 'FOREGROUND_SERVICE_LOCATION', 'POST_NOTIFICATIONS', 'WAKE_LOCK'])
    # Izin bawaan pustaka yang tidak dipakai aplikasi ini dibuang. Lokasi di latar belakang sengaja tidak diminta.
    perms += ''.join(f'    <uses-permission android:name="android.permission.{p}" tools:node="remove"/>\n' for p in ['RECORD_AUDIO', 'WRITE_EXTERNAL_STORAGE', 'READ_EXTERNAL_STORAGE', 'ACCESS_BACKGROUND_LOCATION'])
    perms += '    <uses-feature android:name="android.hardware.camera" android:required="false"/>\n'
    s = s.replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
    s = re.sub(r'(<manifest[^>]*>\n)', lambda x: x[1] + perms, s, count=1)
    s = re.sub(r'android:label="[^"]*"', f'android:label="{NAME}"', s, count=1)
    s = s.replace('<application', '<application\n        android:allowBackup="false"\n        android:usesCleartextTraffic="false"', 1)
    # Membuka Google Maps, peta lain, telepon, dan browser.
    q = '<intent><action android:name="android.intent.action.VIEW"/><data android:scheme="google.navigation"/></intent><intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent><intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>'
    s = s.replace('<queries>', '<queries>' + q, 1) if '<queries>' in s else s.replace('</manifest>', f'<queries>{q}</queries></manifest>')
    m.write_text(s)

k = root / 'android/app/src/main/kotlin/id/wasteintelligence/waste_intelligence/MainActivity.kt'
assert k.exists()
k.write_text('''package id.wasteintelligence.waste_intelligence

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Menyimpan laporan langsung ke folder Download tanpa izin penyimpanan (Android 10 ke atas). */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("tugas", "Tugas dan kabar layanan", NotificationManager.IMPORTANCE_HIGH))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wi/berkas").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "simpan" -> result.success(save(call.argument("nama")!!, call.argument("jenis")!!, call.argument("isi")!!))
                    "buka" -> {
                        startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(call.argument("uri")), call.argument("jenis")).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("berkas", e.message, null)
            }
        }
    }

    private fun save(name: String, mime: String, bytes: ByteArray): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return null
        try {
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
        contentResolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        return uri.toString()
    }
}
''')

g = root / 'android/app/build.gradle.kts'
g.write_text(g.read_text().replace('minSdk = flutter.minSdkVersion', 'minSdk = 24'))

res, icons = root / 'android/app/src/main/res', root / 'tool/ikon'
for d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']:
    shutil.copy(icons / f'mipmap-{d}.png', res / f'mipmap-{d}/ic_launcher.png')
def write(name, text):
    p = res / name
    p.parent.mkdir(exist_ok=True)
    p.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + text)
def vector(main, leaf, vein):
    line = f'android:strokeColor="{main}" android:strokeLineCap="round" android:strokeLineJoin="round"'
    dot = lambda x, y: f'<path android:pathData="M{x - 6.6},{y}a6.6,6.6 0,1 1,13.2 0a6.6,6.6 0,1 1,-13.2 0" android:fillColor="{main}"/>'
    return f'''<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
  <group android:translateX="25" android:translateY="27.5" android:scaleX=".46" android:scaleY=".46">
    <path android:pathData="M100.6,51.1A42,42 0,1 1,69.1 21" {line} android:strokeWidth="10"/>
    <path android:pathData="M39,49L49.5,77L60,55L70.5,77L81,49" {line} android:strokeWidth="6.5"/>
    {dot(39, 49)}{dot(60, 55)}{dot(81, 49)}
    <path android:pathData="M69,24C70,6 88,-1 112,4C114,26 101,41 82,37C75,35.5 69.5,31 69,24Z" android:fillColor="{leaf}"/>
    <path android:pathData="M71,27C83,24 94,17 103,11" android:strokeColor="{vein}" android:strokeWidth="3" android:strokeLineCap="round"/>
  </group>
</vector>'''
write('drawable/ic_foreground.xml', vector('#FFFFFF', '#A8E6B2', '#145A3A'))
write('drawable/ic_monochrome.xml', vector('#FFFFFF', '#FFFFFF', '#00FFFFFF'))
write('drawable/ic_latar.xml', '<shape xmlns:android="http://schemas.android.com/apk/res/android"><gradient android:angle="315" android:startColor="#2E9D63" android:endColor="#145A3A"/></shape>')
write('drawable/kosong.xml', '<shape xmlns:android="http://schemas.android.com/apk/res/android"><solid android:color="@android:color/transparent"/></shape>')
write('values/wi.xml', '<resources><color name="pembuka">#DDF7E5</color></resources>')
write('mipmap-anydpi-v26/ic_launcher.xml', '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@drawable/ic_latar"/><foreground android:drawable="@drawable/ic_foreground"/><monochrome android:drawable="@drawable/ic_monochrome"/></adaptive-icon>')
for d in ['drawable', 'drawable-v21']:
    write(f'{d}/launch_background.xml', '<layer-list xmlns:android="http://schemas.android.com/apk/res/android"><item android:drawable="@color/pembuka"/></layer-list>')
for v, parent in [('values', 'Light'), ('values-night', 'Black')]:
    f = res / v / 'styles.xml'
    # Android 12 ke atas menampilkan ikon sendiri lebih dulu; dikosongkan supaya logo tidak muncul dua kali.
    launch = f'''<style name="LaunchTheme" parent="@android:style/Theme.{parent}.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/pembuka</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/kosong</item>
    </style>'''
    write(f'{v}-v31/styles.xml', '<resources>' + launch + re.search(r'<style name="NormalTheme".*?</style>', f.read_text(), re.S)[0] + '</resources>')

for f in ['192', '512', 'maskable-192', 'maskable-512']:
    shutil.copy(icons / f'web-{f}.png', root / f'web/icons/Icon-{f}.png')
shutil.copy(icons / 'favicon.png', root / 'web/favicon.png')
mf = root / 'web/manifest.json'
j = json.loads(mf.read_text())
j.update(name=NAME, short_name=NAME, description='Smarter Waste. Cleaner Future.', background_color='#DDF7E5', theme_color='#145A3A')
mf.write_text(json.dumps(j, indent=2))
w = root / 'web/index.html'
w.write_text(w.read_text().replace('<title>waste_intelligence</title>', f'<title>{NAME}</title>').replace('<html>', '<html lang="id">').replace('<body>', '<body style="background:#DDF7E5">').replace('content="waste_intelligence"', f'content="{NAME}"').replace('content="A new Flutter project."', 'content="Smarter Waste. Cleaner Future."'))
(root / 'test/widget_test.dart').unlink(missing_ok=True)
