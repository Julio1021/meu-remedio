#!/usr/bin/env python3
"""Aplica a configuração nativa (Android/iOS) depois de `flutter create .`.

Uso (na raiz do projeto):
    flutter create --org br.com.meuremedio --platforms=android,ios .
    python3 tool/setup_platforms.py
"""
import os
import pathlib
import re
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PLAT = ROOT / "platform"

# Chave de assinatura fixa (vem dos Secrets do GitHub, nunca do repositório):
# todas as versões saem com a mesma assinatura e instalam por cima.
STORE = os.environ.get("MR_KEYSTORE_PATH", "")
STORE_PASS = os.environ.get("MR_KEYSTORE_PASSWORD", "")
ALIAS = "meuremedio"


def done(msg):
    print(f"  ✓ {msg}")


def android():
    app = ROOT / "android" / "app"
    if not app.exists():
        sys.exit("Pasta android/ não encontrada. Rode antes: flutter create --platforms=android,ios .")
    main = app / "src" / "main"
    shutil.copy(PLAT / "android" / "AndroidManifest.xml", main / "AndroidManifest.xml")
    done("AndroidManifest.xml (permissões e receivers de notificação)")
    dst = main / "res" / "drawable"
    dst.mkdir(parents=True, exist_ok=True)
    shutil.copy(PLAT / "android" / "res" / "drawable" / "ic_stat_pill.xml", dst / "ic_stat_pill.xml")
    done("ícone da notificação (ic_stat_pill)")
    raw = main / "res" / "raw"
    raw.mkdir(parents=True, exist_ok=True)
    for f in (PLAT / "android" / "res" / "raw").iterdir():
        shutil.copy(f, raw / f.name)
    done("sons próprios dos lembretes (res/raw: mr_lembrete, mr_aviso)")
    shutil.copy(PLAT / "android" / "proguard-rules.pro", app / "proguard-rules.pro")
    kt = main / "kotlin" / "br" / "com" / "meuremedio" / "meu_remedio"
    kt.mkdir(parents=True, exist_ok=True)
    for old in (main / "kotlin").rglob("MainActivity.kt"):
        old.unlink()
    for old in (main / "java").rglob("MainActivity.java") if (main / "java").exists() else []:
        old.unlink()
    for f in (PLAT / "android" / "kotlin").glob("*.kt"):
        shutil.copy(f, kt / f.name)
    done("Kotlin (MainActivity, motor nativo de lembretes e receivers)")
    # Registra o AlarmsPlugin junto dos plugins do Flutter: assim a ponte
    # do motor nativo existe também no isolate de fundo que trata
    # TOMEI/ADIAR com o app fechado (ele reagenda os próximos lembretes).
    registrant = (
        app / "src" / "main" / "java" / "io" / "flutter" / "plugins"
        / "GeneratedPluginRegistrant.java"
    )
    if registrant.exists():
        s = registrant.read_text()
        if "AlarmsPlugin" not in s:
            marker = "public static void registerWith(@NonNull FlutterEngine flutterEngine) {"
            if marker not in s:
                sys.exit("GeneratedPluginRegistrant sem registerWith: não consegui registrar o AlarmsPlugin")
            s = s.replace(
                marker,
                marker
                + "\n    flutterEngine.getPlugins().add(new br.com.meuremedio.meu_remedio.AlarmsPlugin());",
                1,
            )
            registrant.write_text(s)
        done("AlarmsPlugin registrado (ponte nativa também em segundo plano)")
    else:
        sys.exit("GeneratedPluginRegistrant.java não encontrado: rode flutter create antes")
    done("keep.xml e proguard-rules.pro (recursos e classes das notificações no modo release)")

    kts = app / "build.gradle.kts"
    groovy = app / "build.gradle"
    signing = bool(STORE and STORE_PASS and pathlib.Path(STORE).exists())
    if not signing:
        print("  ! Chave de assinatura não configurada: APK com assinatura temporária.")
    if kts.exists():
        s = kts.read_text()
        if signing and 'create("meuremedio")' not in s:
            block = (
                "    signingConfigs {\n"
                '        create("meuremedio") {\n'
                f'            storeFile = file("{STORE}")\n'
                f'            storePassword = "{STORE_PASS}"\n'
                f'            keyAlias = "{ALIAS}"\n'
                f'            keyPassword = "{STORE_PASS}"\n'
                "        }\n"
                "    }\n\n"
                "    buildTypes {"
            )
            s = s.replace("    buildTypes {", block, 1)
            s = s.replace('signingConfig = signingConfigs.getByName("debug")',
                          'signingConfig = signingConfigs.getByName("meuremedio")')
            if 'getByName("meuremedio")' not in s:
                sys.exit("Não consegui configurar a assinatura no build.gradle.kts")
            done("assinatura fixa")
        if "isCoreLibraryDesugaringEnabled" not in s:
            s = re.sub(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", s, count=1)
        if "desugar_jdk_libs" not in s:
            s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
        s = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = maxOf(flutter.minSdkVersion, 23)", s)
        if "checkReleaseBuilds" not in s:
            # O lint do Android pode travar em bibliotecas de terceiros; não afeta o app.
            s = s.replace("    buildTypes {", "    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n\n    buildTypes {", 1)
        kts.write_text(s)
        done("build.gradle.kts (desugaring + minSdk 23)")
    elif groovy.exists():
        s = groovy.read_text()
        if "coreLibraryDesugaringEnabled" not in s:
            s = re.sub(r"compileOptions\s*\{", "compileOptions {\n        coreLibraryDesugaringEnabled true", s, count=1)
        if "desugar_jdk_libs" not in s:
            s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
        s = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion Math.max(flutter.minSdkVersion, 23)", s)
        s = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = Math.max(flutter.minSdkVersion, 23)", s)
        groovy.write_text(s)
        done("build.gradle (desugaring + minSdk 23)")
    else:
        print("  ! build.gradle não encontrado — habilite coreLibraryDesugaring manualmente (veja README).")


def ios():
    runner = ROOT / "ios" / "Runner"
    if not runner.exists():
        print("  - iOS ignorado (pasta ios/ não existe)")
        return
    shutil.copy(PLAT / "ios" / "AppDelegate.swift", runner / "AppDelegate.swift")
    done("AppDelegate.swift (ações de notificação em segundo plano)")
    plist = runner / "Info.plist"
    s = plist.read_text()
    extra = {
        "NSCameraUsageDescription": "Usada para fotografar a embalagem do medicamento.",
        "NSPhotoLibraryUsageDescription": "Usada para anexar a foto de um medicamento.",
        "CFBundleDisplayName": None,
    }
    for k, v in extra.items():
        if v and k not in s:
            s = s.replace("<dict>", f"<dict>\n\t<key>{k}</key>\n\t<string>{v}</string>", 1)
    s = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\1Meu Remédio\2", s)
    plist.write_text(s)
    done("Info.plist (câmera/fotos, nome exibido)")


def tests():
    wt = ROOT / "test" / "widget_test.dart"
    if wt.exists() and "MyApp" in wt.read_text():
        wt.unlink()
        done("removido test/widget_test.dart gerado pelo template")


if __name__ == "__main__":
    print("Configurando plataformas…")
    android()
    ios()
    tests()
    print("Pronto. Agora rode: flutter pub get && flutter run")
