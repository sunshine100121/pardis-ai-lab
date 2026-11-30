"""Fail closed if Qwen/native/model/storage or F1 hosting drift from 0.2.0."""
import ast, json, pathlib, subprocess

BASE='b848d9920e59b0af7bed6d1d335ece6652987cc1'
ROOT=pathlib.Path(__file__).resolve().parents[1]
def git(*args):
    return subprocess.check_output(['git',*args],cwd=ROOT)
# Keep the native inference engine, original model location and bridge byte-for-byte protected.
# M11-M19 intentionally add DB tables and limited hosting/model/settings code.
# Review only these five exact blobs; every further edit fails closed until re-reviewed.
APPROVED_034_BLOBS = {
    "lib/data/local/database/app_database.dart": "b32a76ac58fb6a17b8e7bd2bcd5541ea72dc8a75",
    "lib/features/hosting/lan_probe_runner.dart": "55dbb6a58ad449bbd05525e4a08aa524fb5145dd",
    "lib/features/hosting/presentation/device_hosting_provider.dart": "dfe7df4f80d738b362c699083bf1b9bfa318b456",
    "lib/features/models/presentation/providers/model_manager_provider.dart": "5dc5ab12ceef1f96144cf096d344b8c420728361",
    "lib/features/settings/domain/entities/inference_settings.dart": "6795ebe5d6a717c9bc809abdb8c2cb0d1c1fd726",
}
protected=['lib/inference','native','lib/data/storage/model_storage.dart',
           'lib/core/platform/device_info.dart','lib/core/storage/app_directories.dart',
           'android/app/src/main/kotlin/app/ondevicellm/ondevice_llm/NativeBridge.kt']
assert not git('diff',BASE,'--',*protected).strip(), 'PROTECTED_RUNTIME_DRIFT'
reviewed_paths=list(APPROVED_034_BLOBS)
changed=set(git('diff','--name-only',BASE,'--',
                'lib/data/local/database','lib/features/hosting',
                'lib/features/models/presentation/providers/model_manager_provider.dart',
                'lib/features/settings/domain/entities/inference_settings.dart').decode().splitlines())
assert changed==set(reviewed_paths), 'UNREVIEWED_STORAGE_HOSTING_OR_SETTINGS_DIFF'
for path,expected_blob in APPROVED_034_BLOBS.items():
    assert git('hash-object',path).decode().strip()==expected_blob, 'REVIEWED_BLOB_CHANGED:'+path
for name in ('PalaRuntime.kt','PalaHostService.kt','PalaDiagnostics.kt'):
    assert not list((ROOT/'android').rglob(name)), 'F1_CODE_PRESENT'
activity=(ROOT/'android/app/src/main/kotlin/app/ondevicellm/ondevice_llm/MainActivity.kt').read_text(encoding='utf-8')
for forbidden in ('PalaRuntime','shouldDestroyEngineWithHost','provideFlutterEngine','PARTIAL_WAKE_LOCK'):
    assert forbidden not in activity, forbidden
en=json.loads((ROOT/'lib/l10n/app_en.arb').read_text(encoding='utf-8'))
fa=json.loads((ROOT/'lib/l10n/app_fa.arb').read_text(encoding='utf-8'))
assert fa['@@locale']=='fa'
assert all(key in fa for key in en)
tree=ast.parse((ROOT/'docs/provenance/apply_020_overlay.py').read_text(encoding='utf-8'))
translations=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='translations' for t in n.targets))
assert len(translations)==334 and all(fa[k]==v for k,v in translations.items())
compatibility_paths=git('ls-tree','-r','--name-only','5663b264afb77026014f81b69e04b1d00ab8a098','--',
    'lib/data/local/database','lib/data/storage/model_storage.dart','lib/core/storage/app_directories.dart',
    'lib/features/settings/domain/entities/inference_settings.dart',
    'lib/features/settings/presentation/providers/settings_provider.dart',
    'lib/features/settings/data/remote_key_store.dart',
    'lib/features/models/presentation/providers/model_manager_provider.dart',
    'lib/features/backup/local_backup_service.dart','pubspec.lock').decode().splitlines()
assert compatibility_paths
for path in compatibility_paths:
    if path in APPROVED_034_BLOBS:
        continue  # Exact reviewed blob SHA pinned above; additive changes covered by dedicated tests.
    installed=git('show','5663b264afb77026014f81b69e04b1d00ab8a098:'+path)
    installed=installed.replace(b'\r\n',b'\n')
    if path == 'lib/features/settings/domain/entities/inference_settings.dart':
        old=b"""      listeningModel: text('listeningModel', 32) == 'parakeet-v3'
          ? 'parakeet-v3'
          : '',"""
        new=b"""      listeningModel: switch (text('listeningModel', 32)) {
        'parakeet-v3' => 'parakeet-v3',
        'android-local' => 'android-local',
        'whisper-fa' => 'whisper-fa',
        'vosk-fa' => 'vosk-fa',
        _ => '',
      },"""
        assert installed.count(old)==1, 'UNEXPECTED_INSTALLED_SETTINGS_BASELINE'
        installed=installed.replace(old,new,1)
        format_old=b"""              [
                for (var i = 0; i < a.length; i++) same(a[i], b[i]),
              ].every((x) => x)"""
        format_new=b"""              [for (var i = 0; i < a.length; i++) same(a[i], b[i])]
                  .every((x) => x)"""
        assert installed.count(format_old)==1, 'UNEXPECTED_SETTINGS_FORMAT_BASELINE'
        installed=installed.replace(format_old,format_new,1)
    if path == 'lib/features/backup/local_backup_service.dart':
        # R19: only the explicitly reviewed memory-policy preference is added
        # to encrypted backup metadata; no other backup logic may drift.
        old_key = b"    'chat_model_pins_v1',\n"
        new_key = (b"    'chat_model_pins_v1',\n"
                   b"    // Owner-selected personal-memory learning, retention and reply preferences.\n"
                   b"    'pala_memory_preferences_v1',\n"
                   b"    // Preserve the owner's explicit STT/TTS and Android Persian voice selections.\n"
                   b"    'pala_voice_stt_model_choice_v1',\n"
                   b"    'pala_voice_tts_model_choice_v1',\n"
                   b"    'pala_voice_android_tts_engine_v1',\n"
                   b"    'pala_voice_android_tts_voice_v1',\n"
                   b"    // Per-archive bookmarks and the last article visited are owner data.\n"
                   b"    'pala_zim_reader_r14_v1',\n"
                   b"    // Owner metadata: source selection, local file index and HA read configuration.\n"
                   b"    // File grants and the secure-storage HA token are NOT part of this backup.\n"
                   b"    'pala_folder_library_v1',\n"
                   b"    'pala_ha_read_config_v1',\n")
        assert installed.count(old_key) == 1, 'R19_BACKUP_BASELINE_CHANGED'
        installed = installed.replace(old_key, new_key, 1)
        old_excluded = b"    'device_host_access_token': 'Secret; never included in a backup.',\n"
        new_excluded = (old_excluded
            + b"    'pala_ha_read_token_v1': 'HA credential is in secure storage, never exported.',\n"
            + b"    'pala_zim_read_status_v1': 'Transient read diagnostics, rebuilt per request.',\n")
        assert installed.count(old_excluded) == 1, 'R19_SECRET_EXCLUSIONS_BASELINE_CHANGED'
        installed = installed.replace(old_excluded, new_excluded, 1)
    if path == 'pubspec.lock':
        # Only five known video_player packages may be added. Preserve every
        # original locked package hash/version; never weaken model/data checks.
        import re
        current=(ROOT/path).read_bytes().replace(b'\r\n',b'\n')
        for name in (b'video_player', b'video_player_android',
                     b'video_player_avfoundation',
                     b'video_player_platform_interface', b'video_player_web'):
            pattern=rb'(?m)^  '+name+rb':\\n(?: {4,}[^\\n]*\\n)*'
            # Build with literal newline regex escapes, not escaped backslash.
            pattern=pattern.replace(b'\\\\n', b'\\n')
            current,count=re.subn(pattern,b'',current)
            assert count==1, 'VIDEO_DEPENDENCY_MISSING_OR_DUPLICATED:'+name.decode()
        for new,old in ((b'  dart: ">=3.13.4 <4.0.0"',b'  dart: ">=3.12.0 <4.0.0"'),
                        (b'  flutter: ">=3.47.5"',b'  flutter: ">=3.44.0"')):
            assert current.count(new)==1, 'SDK_LOCK_CHANGE_UNEXPECTED'
            current=current.replace(new,old,1)
        assert current==installed, 'UNRELATED_DEPENDENCY_OR_STORAGE_DRIFT'
        continue
    assert (ROOT/path).read_bytes().replace(b'\r\n',b'\n')==installed, 'INSTALL_STORAGE_SETTINGS_OR_DEPENDENCY_DIFF:'+path
print(json.dumps({'runtime_baseline':'PASS','f1_absent':'PASS','persian_334_keys':'PASS',
                  'installed_model_path_and_database_source_compatibility':'PASS',
                  'reviewed_m11_m19_blobs':'PINNED',
                  'device_database_migration':'NOT_VERIFIED'}))
