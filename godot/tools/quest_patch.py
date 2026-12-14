#!/usr/bin/env python3
"""Патчит APK, собранный Godot без Gradle, чтобы он запускался в Meta Quest как VR-приложение.
Добавляет Khronos OpenXR loader (libopenxr_loader.so) и записи манифеста OpenXR/Quest,
затем выравнивает и подписывает APK.
Использование: quest_patch.py in.apk out.apk loader_dir keystore storepass alias"""
import os, re, shutil, subprocess, sys, tempfile
src, dst, loader, ks, kspass, alias = sys.argv[1:7]
work = tempfile.mkdtemp(prefix='qp_')
dec = os.path.join(work, 'dec')
subprocess.run(['apktool', 'd', '-f', '-s', '-o', dec, src], check=True, stdout=subprocess.DEVNULL, stderr=None)
man_p = os.path.join(dec, 'AndroidManifest.xml')
m = open(man_p, encoding='utf-8').read()
def add_once(text, anchor, snippet):
    if snippet.strip() in text: return text
    return text.replace(anchor, snippet + anchor, 1)
perms = ('<uses-permission android:name="org.khronos.openxr.permission.OPENXR"/>\n'
         '<uses-permission android:name="org.khronos.openxr.permission.OPENXR_SYSTEM"/>\n'
         '<uses-feature android:name="android.hardware.vr.headtracking" android:required="true" android:version="1"/>\n'
         '<queries><provider android:authorities="org.khronos.openxr.runtime_broker;org.khronos.openxr.system_runtime_broker"/>'
         '<intent><action android:name="org.khronos.openxr.OpenXRRuntimeService"/></intent>'
         '<intent><action android:name="org.khronos.openxr.OpenXRApiLayerService"/></intent></queries>\n')
m = add_once(m, '<application', perms)
m = add_once(m, '</application>', '<meta-data android:name="com.oculus.supportedDevices" android:value="quest2|questpro|quest3|quest3s"/>\n')
# категории VR рядом с LAUNCHER
launcher = '<category android:name="android.intent.category.LAUNCHER"/>'
assert launcher in m, 'launcher category not found'
if 'com.oculus.intent.category.VR' not in m:
    m = m.replace(launcher, launcher + '<category android:name="com.oculus.intent.category.VR"/>'
                  '<category android:name="org.khronos.openxr.intent.category.IMMERSIVE_HMD"/>', 1)
open(man_p, 'w', encoding='utf-8').write(m)
# apktool декодирует пустой mipmap themed_icon как false, aapt2 такое не собирает
import glob
for f in glob.glob(os.path.join(dec, 'res', 'values*', 'mipmaps.xml')):
    t = open(f, encoding='utf-8').read()
    t2 = re.sub(r'\s*<item type="mipmap" name="[^"]+">(false|true)</item>', '', t)
    if t2 != t:
        open(f, 'w', encoding='utf-8').write(t2)
        names = re.findall(r'<item type="mipmap" name="([^"]+)">(?:false|true)</item>', t)
        pub = os.path.join(dec, 'res', 'values', 'public.xml')
        pt = open(pub, encoding='utf-8').read()
        for n in names:
            if not glob.glob(os.path.join(dec, 'res', 'mipmap*', n + '.*')):
                pt = re.sub(r'\s*<public type="mipmap" name="%s"[^>]*/>' % re.escape(n), '', pt)
        open(pub, 'w', encoding='utf-8').write(pt)
for abi in ('arm64-v8a',):
    d = os.path.join(dec, 'lib', abi); os.makedirs(d, exist_ok=True)
    shutil.copy(os.path.join(loader, 'jni', abi, 'libopenxr_loader.so'), d)
unal = os.path.join(work, 'unaligned.apk')
subprocess.run(['apktool', 'b', '-o', unal, dec], check=True, stdout=subprocess.DEVNULL, stderr=None)
ali = os.path.join(work, 'aligned.apk')
subprocess.run(['zipalign', '-f', '-p', '4', unal, ali], check=True)
subprocess.run(['apksigner', 'sign', '--ks', ks, '--ks-pass', 'pass:' + kspass, '--ks-key-alias', alias, '--out', dst, ali], check=True)
subprocess.run(['apksigner', 'verify', dst], check=True)
shutil.rmtree(work)
print('OK', dst)
