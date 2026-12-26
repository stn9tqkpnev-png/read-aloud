#!/data/data/com.termux/files/usr/bin/bash
set -e
D="$HOME/read-aloud-app"
mkdir -p "$D/res/values" "$D/res/mipmap" "$D/res/xml"
rm -rf "$D/src"
mkdir -p "$D/src/com/workbenchnote/readaloud"
cd "$D"
NEED=""
command -v javac >/dev/null 2>&1 || NEED="$NEED openjdk-17"
command -v aapt2 >/dev/null 2>&1 || NEED="$NEED aapt2"
command -v d8 >/dev/null 2>&1 || NEED="$NEED d8"
command -v apksigner >/dev/null 2>&1 || NEED="$NEED apksigner"
command -v zip >/dev/null 2>&1 || NEED="$NEED zip"
if [ -n "$NEED" ]; then pkg install -y $NEED; fi
pkg install -y zipalign >/dev/null 2>&1 || true
cat > AndroidManifest.xml <<'EOF_0'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.workbenchnote.readaloud" android:versionCode="87" android:versionName="2.7">
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <application android:theme="@android:style/Theme.Material.NoActionBar" android:label="読み上げ" android:icon="@mipmap/icon" android:allowBackup="false" android:hasFragileUserData="true">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <activity android:name=".ReadActivity" android:exported="true" android:label="読み上げ" android:theme="@android:style/Theme.Translucent.NoTitleBar">
            <intent-filter>
                <action android:name="android.intent.action.PROCESS_TEXT" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
        </activity>
        <service android:name=".AccessService" android:exported="true"
            android:label="読み上げ" android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data android:name="android.accessibilityservice" android:resource="@xml/access_config" />
        </service>
        <service android:name=".ReadTileService" android:exported="true"
            android:label="読み上げ" android:icon="@mipmap/icon"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">
            <intent-filter>
                <action android:name="android.service.quicksettings.action.QS_TILE" />
            </intent-filter>
        </service>
        <receiver android:name=".ControlReceiver" android:exported="false">
            <intent-filter>
                <action android:name="com.workbenchnote.readaloud.PAUSE" />
                <action android:name="com.workbenchnote.readaloud.NEXT" />
                <action android:name="com.workbenchnote.readaloud.STOP" />
            </intent-filter>
        </receiver>
    </application>
</manifest>
EOF_0
cat > res/values/strings.xml <<'EOF_1'
<?xml version="1.0" encoding="utf-8"?>
<resources><string name="app_name">読み上げ</string><string name="access_desc">画面の文字を、選んだ声で読み上げます。クイック設定のタイルから範囲を選んで読み上げます。</string></resources>
EOF_1
cat > src/com/workbenchnote/readaloud/MainActivity.java <<'EOF_2'
package com.workbenchnote.readaloud;

import android.app.Activity;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.speech.tts.Voice;
import android.view.View;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import java.util.ArrayList;
import java.util.List;

public class MainActivity extends Activity {
    private Tts tts;
    private EditText input;
    private Spinner voiceSpinner;
    private Spinner engineSpinner;
    private List<Voice> voices = new ArrayList<>();
    private TextView rateLabel;
    private TextView pitchLabel;
    private SharedPreferences prefs;
    private TextView dictCountLabel;
    private LinearLayout dictListLayout;

    private int dp(int v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences("settings", MODE_PRIVATE);
        Tts.cleanupOldVoicevoxFiles(this);
        ScrollView scroll = new ScrollView(this);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(24), dp(48), dp(24), dp(24));
        root.setBackgroundColor(Color.rgb(15, 18, 28));
        scroll.setBackgroundColor(Color.rgb(15, 18, 28));
        scroll.addView(root);

        TextView title = new TextView(this);
        title.setText("読み上げ v2.7");
        title.setTextColor(Color.WHITE);
        title.setTextSize(28);
        root.addView(title);

        TextView desc = new TextView(this);
        desc.setText("スピーカーのボタンを押して範囲を選ぶか、操作バーの再生で画面全体を読み上げます。文章を選択して「読み上げ」を選ぶ、共有する、ここに貼り付ける方法もあります。パスワード欄は読みません。文章は選んだ音声エンジンへ渡ります。エンジンや声によっては、ネットワーク経由で音声を作る場合があります。");
        desc.setTextColor(Color.rgb(167, 176, 188));
        desc.setTextSize(16);
        desc.setPadding(0, dp(12), 0, dp(16));
        root.addView(desc);

        input = new EditText(this);
        input.setHint("読み上げる文章");
        input.setTextColor(Color.WHITE);
        input.setHintTextColor(Color.rgb(120, 130, 145));
        input.setMinLines(4);
        input.setGravity(android.view.Gravity.TOP);
        input.setBackground(cardBg());
        input.setPadding(dp(16), dp(12), dp(16), dp(12));
        root.addView(input);

        Button paste = button(root, "クリップボードから貼り付け");
        paste.setOnClickListener(v -> {
            ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
            if (cm.hasPrimaryClip() && cm.getPrimaryClip().getItemCount() > 0) {
                CharSequence cs = cm.getPrimaryClip().getItemAt(0).coerceToText(this);
                if (cs != null) input.setText(cs);
            }
        });

        Button speak = button(root, "読み上げる");
        speak.setOnClickListener(v -> {
            saveVoice();
            tts.speak(input.getText().toString());
        });
        Button sample = button(root, "声の試聴");
        sample.setOnClickListener(v -> {
            saveVoice();
            tts.speak("これは読み上げの声の試聴です。速さと高さを変えて、聞きやすい声にしてください。");
        });
        Button stop = button(root, "止める");
        stop.setOnClickListener(v -> tts.stop());


        label(root, "音声エンジン（Googleの声用）");
        engineSpinner = new Spinner(this);
        root.addView(engineSpinner);
        label(root, "声");
        voiceSpinner = new Spinner(this);
        root.addView(voiceSpinner);

        rateLabel = label(root, "");
        SeekBar rate = new SeekBar(this);
        rate.setMax(150);
        rate.setProgress(prefs.getInt("rate", 100) - 50);
        root.addView(rate);
        rate.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar s, int p, boolean fromUser) {
                int v = p + 50;
                rateLabel.setText("速さ: " + v + "%");
                prefs.edit().putInt("rate", v).apply();
            }
            public void onStartTrackingTouch(SeekBar s) {}
            public void onStopTrackingTouch(SeekBar s) {}
        });
        rateLabel.setText("速さ: " + prefs.getInt("rate", 100) + "%");

        pitchLabel = label(root, "");
        SeekBar pitch = new SeekBar(this);
        pitch.setMax(150);
        pitch.setProgress(prefs.getInt("pitch", 100) - 50);
        root.addView(pitch);
        pitch.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar s, int p, boolean fromUser) {
                int v = p + 50;
                pitchLabel.setText("声の高さ: " + v + "%");
                prefs.edit().putInt("pitch", v).apply();
            }
            public void onStartTrackingTouch(SeekBar s) {}
            public void onStopTrackingTouch(SeekBar s) {}
        });
        pitchLabel.setText("声の高さ: " + prefs.getInt("pitch", 100) + "%");

        label(root, "アイコンの色");
        final android.widget.TextView colorPreview = new android.widget.TextView(this);
        colorPreview.setText("\u2699 \u25B6 \u2715");
        colorPreview.setTextSize(28);
        colorPreview.setTextColor(prefs.getInt("iconColor", Color.WHITE));
        colorPreview.setShadowLayer(6f, 2f, 2f, Color.BLACK);
        root.addView(colorPreview);
        Button colorBtn = new Button(this);
        android.graphics.drawable.GradientDrawable cbg =
                new android.graphics.drawable.GradientDrawable();
        cbg.setColor(prefs.getInt("iconColor", Color.WHITE));
        cbg.setCornerRadius(dp(12));
        colorBtn.setBackground(cbg);
        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(dp(150), dp(44));
        clp.setMargins(0, dp(6), 0, dp(6));
        colorBtn.setLayoutParams(clp);
        colorBtn.setOnClickListener(v -> showColorDialog(colorPreview, colorBtn, "iconColor"));
        root.addView(colorBtn);
        label(root, "アイコンの透過率");
        SeekBar iconAlpha = new SeekBar(this);
        iconAlpha.setMax(255);
        iconAlpha.setProgress(prefs.getInt("iconAlpha", 255));
        root.addView(iconAlpha);
        iconAlpha.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar s, int v, boolean fromUser) {
                prefs.edit().putInt("iconAlpha", v).apply();
            }
            public void onStartTrackingTouch(SeekBar s) {}
            public void onStopTrackingTouch(SeekBar s) {}
        });
        label(root, "スピーカーアイコンの色");
        Button speakerBtn = new Button(this);
        android.graphics.drawable.GradientDrawable sbg =
                new android.graphics.drawable.GradientDrawable();
        sbg.setColor(prefs.getInt("speakerColor", Color.rgb(242, 242, 242)));
        sbg.setCornerRadius(dp(12));
        speakerBtn.setBackground(sbg);
        LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(dp(150), dp(44));
        slp.setMargins(0, dp(6), 0, dp(6));
        speakerBtn.setLayoutParams(slp);
        speakerBtn.setOnClickListener(v -> showColorDialog(colorPreview, speakerBtn, "speakerColor"));
        root.addView(speakerBtn);
        label(root, "スピーカーアイコンの透過率");
        SeekBar speakerAlpha = new SeekBar(this);
        speakerAlpha.setMax(255);
        speakerAlpha.setProgress(prefs.getInt("speakerAlpha", 255));
        root.addView(speakerAlpha);
        speakerAlpha.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar s, int v, boolean fromUser) {
                prefs.edit().putInt("speakerAlpha", v).apply();
            }
            public void onStartTrackingTouch(SeekBar s) {}
            public void onStopTrackingTouch(SeekBar s) {}
        });

        label(root, "読み方");
        String[][] switches = {
                {"URLを読み飛ばす", "skipUrl"},
                {"記号を読み飛ばす", "skipSymbols"},
                {"文のあいだを長く空ける", "longPause"}};
        for (String[] sw : switches) {
            android.widget.Switch s = new android.widget.Switch(this);
            s.setText(sw[0]);
            s.setTextColor(Color.WHITE);
            s.setChecked(prefs.getBoolean(sw[1], sw[1].equals("skipUrl")));
            final String key = sw[1];
            s.setOnCheckedChangeListener((v, checked) ->
                    prefs.edit().putBoolean(key, checked).apply());
            root.addView(s);
        }

        label(root, "読み方の辞書");
        dictCountLabel = new TextView(this);
        dictCountLabel.setTextColor(Color.rgb(167, 176, 188));
        dictCountLabel.setTextSize(14);
        root.addView(dictCountLabel);
        dictListLayout = new LinearLayout(this);
        dictListLayout.setOrientation(LinearLayout.VERTICAL);
        root.addView(dictListLayout);
        Button dictAdd = button(root, "辞書に追加する");
        dictAdd.setOnClickListener(v -> showDictEditDialog(null, ""));
        refreshDictionaryList();

        label(root, "声のプリセット");
        for (int i = 1; i <= 3; i++) {
            final int slot = i;
            LinearLayout presetRow = new LinearLayout(this);
            presetRow.setOrientation(LinearLayout.HORIZONTAL);
            presetRow.setLayoutParams(new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT));
            root.addView(presetRow);
            Button save = new Button(this);
            save.setText(slot + "に保存");
            save.setMinWidth(0);
            save.setMinimumWidth(0);
            save.setOnClickListener(v -> {
                saveVoice();
                prefs.edit()
                        .putString("preset" + slot + "voice", prefs.getString("voice", ""))
                        .putInt("preset" + slot + "rate", prefs.getInt("rate", 100))
                        .putInt("preset" + slot + "pitch", prefs.getInt("pitch", 100))
                        .apply();
            });
            LinearLayout.LayoutParams saveLp = new LinearLayout.LayoutParams(
                    0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
            saveLp.setMargins(0, dp(3), dp(3), dp(3));
            presetRow.addView(save, saveLp);
            Button load = new Button(this);
            load.setText(slot + "を使う");
            load.setMinWidth(0);
            load.setMinimumWidth(0);
            load.setOnClickListener(v -> {
                prefs.edit()
                        .putString("voice", prefs.getString("preset" + slot + "voice", ""))
                        .putInt("rate", prefs.getInt("preset" + slot + "rate", 100))
                        .putInt("pitch", prefs.getInt("preset" + slot + "pitch", 100))
                        .apply();
                recreate();
            });
            LinearLayout.LayoutParams loadLp = new LinearLayout.LayoutParams(
                    0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
            loadLp.setMargins(dp(3), dp(3), 0, dp(3));
            presetRow.addView(load, loadLp);
        }

        Button access = button(root, "ユーザー補助の設定を開く");
        access.setOnClickListener(v ->
                startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
        Button overlay = button(root, "選択画面を表示する許可");
        overlay.setOnClickListener(v ->
                startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:" + getPackageName()))));
        setContentView(scroll);
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 1);
        }
        tts = Tts.shared(this, this::loadVoices);
    }

    private ArrayAdapter<String> darkAdapter(List<String> items) {
        ArrayAdapter<String> a = new ArrayAdapter<String>(this,
                android.R.layout.simple_spinner_item, items) {
            @Override
            public android.view.View getView(int pos, android.view.View v,
                    android.view.ViewGroup parent) {
                android.widget.TextView tv = (android.widget.TextView)
                        super.getView(pos, v, parent);
                tv.setTextColor(android.graphics.Color.WHITE);
                tv.setTextSize(16);
                return tv;
            }
            @Override
            public android.view.View getDropDownView(int pos, android.view.View v,
                    android.view.ViewGroup parent) {
                android.widget.TextView tv = (android.widget.TextView)
                        super.getDropDownView(pos, v, parent);
                tv.setTextColor(android.graphics.Color.WHITE);
                tv.setTextSize(16);
                tv.setBackgroundColor(Color.rgb(28, 34, 52));
                tv.setPadding(dp(16), dp(14), dp(16), dp(14));
                return tv;
            }
        };
        a.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        return a;
    }

    private void styleSpinner(Spinner sp) {
        android.graphics.drawable.GradientDrawable bg =
                new android.graphics.drawable.GradientDrawable();
        bg.setColor(Color.rgb(28, 34, 52));
        bg.setCornerRadius(dp(12));
        sp.setPopupBackgroundDrawable(bg);
    }

    private void loadVoices() {
        java.util.List<android.speech.tts.TextToSpeech.EngineInfo> engines = tts.engines();
        List<String> engineNames = new ArrayList<>();
        engineNames.add("標準のエンジン");
        int engineSelected = 0;
        String savedEngine = prefs.getString("engine", "");
        for (int i = 0; i < engines.size(); i++) {
            engineNames.add(engines.get(i).label + " (" + engines.get(i).name + ")");
            if (engines.get(i).name.equals(savedEngine)) engineSelected = i + 1;
        }
        ArrayAdapter<String> engineAdapter = darkAdapter(engineNames);
        styleSpinner(engineSpinner);
        engineSpinner.setAdapter(engineAdapter);
        engineSpinner.setSelection(engineSelected);
        engineSpinner.setOnItemSelectedListener(
                new android.widget.AdapterView.OnItemSelectedListener() {
            public void onItemSelected(android.widget.AdapterView<?> parent,
                    android.view.View v, int pos, long id) {
                String name = pos <= 0 ? "" : engines.get(pos - 1).name;
                if (!name.equals(prefs.getString("engine", ""))) {
                    prefs.edit().putString("engine", name).putString("voice", "").apply();
                    recreate();
                }
            }
            public void onNothingSelected(android.widget.AdapterView<?> parent) {}
        });
        voices = tts.japaneseVoices();
        List<String> names = new ArrayList<>();
        names.add("標準の声（Google）");
        int selected = 0;
        String saved = prefs.getString("voice", "");
        if (saved != null && saved.startsWith("voicevox:")) {
            // 旧版のVOICEVOXの声が保存されていたら標準の声に戻す
            saved = "";
            prefs.edit().putString("voice", "").apply();
        }
        for (int i = 0; i < voices.size(); i++) {
            names.add(voices.get(i).getName());
            if (voices.get(i).getName().equals(saved)) {
                selected = i + 1;
            }
        }
        ArrayAdapter<String> adapter = darkAdapter(names);
        styleSpinner(voiceSpinner);
        voiceSpinner.setAdapter(adapter);
        voiceSpinner.setSelection(selected);
        final boolean[] firstCallback = {true};
        voiceSpinner.setOnItemSelectedListener(
                new android.widget.AdapterView.OnItemSelectedListener() {
            public void onItemSelected(android.widget.AdapterView<?> parent,
                    android.view.View v, int pos, long id) {
                if (firstCallback[0]) { firstCallback[0] = false; return; }
                saveVoice();
                tts.speak("これは読み上げの声の試聴です。");
            }
            public void onNothingSelected(android.widget.AdapterView<?> parent) {}
        });
    }

    private void saveVoice() {
        int pos = voiceSpinner.getSelectedItemPosition();
        String name;
        if (pos <= 0) {
            name = "";
        } else {
            int idx = pos - 1;
            name = idx < voices.size() ? voices.get(idx).getName() : "";
        }
        prefs.edit().putString("voice", name).apply();
    }

    // 辞書は今まで通り「言葉=読み」を1行ずつ dictionary に保存する。
    // 一覧・追加・編集・削除はその中身を読み書きするだけ。
    private java.util.Map<String, String> parseDictionary() {
        java.util.Map<String, String> map = new java.util.LinkedHashMap<>();
        String dict = prefs.getString("dictionary", "");
        if (dict != null) {
            for (String line : dict.split("\n")) {
                int eq = line.indexOf('=');
                if (eq > 0) {
                    String key = line.substring(0, eq).trim();
                    String value = line.substring(eq + 1).trim();
                    if (!key.isEmpty() && !value.isEmpty()) map.put(key, value);
                }
            }
        }
        return map;
    }

    private void storeDictionary(java.util.Map<String, String> map) {
        StringBuilder sb = new StringBuilder();
        for (java.util.Map.Entry<String, String> e : map.entrySet()) {
            sb.append(e.getKey()).append("=").append(e.getValue()).append("\n");
        }
        prefs.edit().putString("dictionary", sb.toString()).commit();
        refreshDictionaryList();
    }

    private void refreshDictionaryList() {
        if (dictListLayout == null || dictCountLabel == null) return;
        java.util.Map<String, String> map = parseDictionary();
        dictCountLabel.setText("登録済み: " + map.size() + "件");
        dictListLayout.removeAllViews();
        if (map.isEmpty()) {
            TextView empty = new TextView(this);
            empty.setText("まだ登録がありません");
            empty.setTextSize(14);
            empty.setTextColor(Color.rgb(167, 176, 188));
            empty.setPadding(0, dp(4), 0, dp(4));
            dictListLayout.addView(empty);
            return;
        }
        for (final java.util.Map.Entry<String, String> e : map.entrySet()) {
            LinearLayout row = new LinearLayout(this);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setGravity(android.view.Gravity.CENTER_VERTICAL);
            row.setPadding(0, dp(3), 0, dp(3));
            TextView text = new TextView(this);
            text.setText(e.getKey() + " → " + e.getValue());
            text.setTextSize(15);
            text.setTextColor(Color.WHITE);
            text.setLayoutParams(new LinearLayout.LayoutParams(
                    0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
            row.addView(text);
            row.addView(smallButton("編集", v ->
                    showDictEditDialog(e.getKey(), e.getValue())));
            row.addView(smallButton("削除", v ->
                    confirmDeleteDict(e.getKey(), e.getValue())));
            dictListLayout.addView(row);
        }
    }

    private Button smallButton(String text, View.OnClickListener listener) {
        Button b = new Button(this);
        b.setText(text);
        b.setTextSize(13);
        b.setTextColor(Color.WHITE);
        b.setAllCaps(false);
        b.setMinWidth(0);
        b.setMinimumWidth(0);
        android.graphics.drawable.GradientDrawable bg =
                new android.graphics.drawable.GradientDrawable();
        bg.setColor(Color.rgb(28, 34, 52));
        bg.setCornerRadius(dp(16));
        b.setBackground(bg);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(64), dp(40));
        lp.setMargins(dp(6), 0, 0, 0);
        b.setLayoutParams(lp);
        b.setGravity(android.view.Gravity.CENTER);
        b.setOnClickListener(listener);
        return b;
    }

    private EditText dictEditField(String hint, String value) {
        EditText edit = new EditText(this);
        edit.setText(value);
        edit.setHint(hint);
        edit.setTextColor(Color.WHITE);
        edit.setHintTextColor(Color.rgb(120, 130, 145));
        edit.setSingleLine(true);
        edit.setBackground(cardBg());
        edit.setPadding(dp(16), dp(12), dp(16), dp(12));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(0, dp(4), 0, dp(4));
        edit.setLayoutParams(lp);
        return edit;
    }

    // oldKey が null なら新規追加。
    private void showDictEditDialog(final String oldKey, String oldValue) {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setPadding(dp(20), dp(10), dp(20), dp(10));
        box.setBackgroundColor(Color.rgb(15, 18, 28));
        final EditText keyEdit = dictEditField("言葉", oldKey == null ? "" : oldKey);
        box.addView(keyEdit);
        final EditText valueEdit = dictEditField("読み", oldValue);
        box.addView(valueEdit);
        new android.app.AlertDialog.Builder(this)
                .setTitle(oldKey == null ? "辞書に追加" : "辞書を編集")
                .setView(box)
                .setPositiveButton("保存", (dialog, which) -> {
                    String key = keyEdit.getText().toString().trim();
                    String value = valueEdit.getText().toString().trim();
                    if (key.isEmpty() || value.isEmpty()
                            || key.contains("=") || key.contains("\n")
                            || value.contains("\n")) {
                        Toast.makeText(this,
                                "言葉と読みの両方を入れてください",
                                Toast.LENGTH_LONG).show();
                        return;
                    }
                    java.util.Map<String, String> map =
                            new java.util.LinkedHashMap<>();
                    boolean placed = false;
                    for (java.util.Map.Entry<String, String> e
                            : parseDictionary().entrySet()) {
                        if (e.getKey().equals(oldKey) || e.getKey().equals(key)) {
                            if (!placed) {
                                map.put(key, value);
                                placed = true;
                            }
                        } else {
                            map.put(e.getKey(), e.getValue());
                        }
                    }
                    if (!placed) map.put(key, value);
                    storeDictionary(map);
                    Toast.makeText(this, "保存しました",
                            Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("キャンセル", null)
                .show();
    }

    private void confirmDeleteDict(final String key, String value) {
        new android.app.AlertDialog.Builder(this)
                .setTitle("辞書から消しますか")
                .setMessage(key + " → " + value)
                .setPositiveButton("消す", (dialog, which) -> {
                    java.util.Map<String, String> map = parseDictionary();
                    map.remove(key);
                    storeDictionary(map);
                    Toast.makeText(this, "消しました",
                            Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("キャンセル", null)
                .show();
    }

    private TextView label(LinearLayout root, String text) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextColor(Color.WHITE);
        t.setTextSize(16);
        t.setPadding(0, dp(16), 0, dp(4));
        root.addView(t);
        return t;
    }

    private android.graphics.drawable.GradientDrawable cardBg() {
        android.graphics.drawable.GradientDrawable bg =
                new android.graphics.drawable.GradientDrawable();
        bg.setColor(Color.rgb(28, 34, 52));
        bg.setCornerRadius(dp(16));
        return bg;
    }

    private Button button(LinearLayout root, String text) {
        Button b = new Button(this);
        b.setText(text);
        b.setTextSize(16);
        boolean primary = false;
        android.graphics.drawable.GradientDrawable bg =
                new android.graphics.drawable.GradientDrawable();
        bg.setColor(primary ? Color.rgb(232, 72, 12) : Color.rgb(28, 34, 52));
        bg.setCornerRadius(dp(28));
        b.setBackground(bg);
        b.setTextColor(Color.WHITE);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(56));
        lp.setMargins(0, dp(6), 0, dp(6));
        root.addView(b, lp);
        return b;
    }


    @Override
    protected void onDestroy() {
        // エンジンは浮遊ボタン側と共通なので、設定画面を閉じても止めない
        super.onDestroy();
    }

    private void showColorDialog(android.widget.TextView preview, Button colorBtn, String key) {
        android.content.SharedPreferences prefs =
                getSharedPreferences("settings", MODE_PRIVATE);
        int cur = prefs.getInt(key, Color.WHITE);
        final int[] rgb = {Color.red(cur), Color.green(cur), Color.blue(cur)};
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setPadding(dp(20), dp(10), dp(20), dp(10));
        final android.widget.TextView sample = new android.widget.TextView(this);
        sample.setText("\u2699 \u25B6 \u2715");
        sample.setTextSize(30);
        sample.setShadowLayer(6f, 2f, 2f, Color.BLACK);
        box.addView(sample);
        final SeekBar[] sliders = new SeekBar[3];
        Runnable refresh = () -> sample.setTextColor(Color.rgb(rgb[0], rgb[1], rgb[2]));
        String[] names = {"赤", "緑", "青"};
        for (int ch = 0; ch < 3; ch++) {
            final int channel = ch;
            android.widget.TextView lab = new android.widget.TextView(this);
            lab.setText(names[ch]);
            box.addView(lab);
            SeekBar bar = new SeekBar(this);
            bar.setMax(255);
            bar.setProgress(rgb[ch]);
            sliders[ch] = bar;
            bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
                public void onProgressChanged(SeekBar s, int v, boolean fromUser) {
                    rgb[channel] = v;
                    refresh.run();
                }
                public void onStartTrackingTouch(SeekBar s) {}
                public void onStopTrackingTouch(SeekBar s) {}
            });
            box.addView(bar);
        }
        int[] palette = {Color.WHITE, Color.rgb(232,72,12), Color.rgb(255,196,0),
                Color.rgb(37,99,235), Color.rgb(22,163,74), Color.rgb(219,39,119),
                Color.rgb(124,58,237), Color.rgb(20,33,61)};
        LinearLayout row = new LinearLayout(this);
        for (int color : palette) {
            Button swatch = new Button(this);
            android.graphics.drawable.GradientDrawable bg =
                    new android.graphics.drawable.GradientDrawable();
            bg.setColor(color);
            bg.setCornerRadius(dp(6));
            swatch.setBackground(bg);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, dp(40), 1f);
            lp.setMargins(dp(3), dp(3), dp(3), dp(3));
            swatch.setLayoutParams(lp);
            swatch.setOnClickListener(v -> {
                rgb[0] = Color.red(color);
                rgb[1] = Color.green(color);
                rgb[2] = Color.blue(color);
                for (int j = 0; j < 3; j++) sliders[j].setProgress(rgb[j]);
                refresh.run();
            });
            row.addView(swatch);
        }
        box.addView(row);
        refresh.run();
        new android.app.AlertDialog.Builder(this)
                .setTitle("アイコンの色")
                .setView(box)
                .setPositiveButton("決定", (d, which) -> {
                    int color = Color.rgb(rgb[0], rgb[1], rgb[2]);
                    prefs.edit().putInt(key, color).apply();
                    preview.setTextColor(color);
                    android.graphics.drawable.GradientDrawable bg =
                            new android.graphics.drawable.GradientDrawable();
                    bg.setColor(color);
                    bg.setCornerRadius(dp(12));
                    colorBtn.setBackground(bg);
                })
                .setNegativeButton("キャンセル", null)
                .show();
    }
}
EOF_2
cat > src/com/workbenchnote/readaloud/ReadActivity.java <<'EOF_3'
package com.workbenchnote.readaloud;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;

public class ReadActivity extends Activity {
    private Tts tts;
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        String text = null;
        Intent i = getIntent();
        if (Intent.ACTION_PROCESS_TEXT.equals(i.getAction())) {
            CharSequence cs = i.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT);
            if (cs != null) text = cs.toString();
        } else if (Intent.ACTION_SEND.equals(i.getAction())) {
            text = i.getStringExtra(Intent.EXTRA_TEXT);
        }
        final String speakText = text;
        tts = Tts.shared(this, () -> {
            if (speakText != null && !speakText.trim().isEmpty()) tts.speak(speakText);
            finish();
        });
    }
    @Override
    protected void onDestroy() {
        // 読み上げが終わるまでエンジンは止めない
        super.onDestroy();
    }
}
EOF_3
cat > src/com/workbenchnote/readaloud/Tts.java <<'EOF_4'
package com.workbenchnote.readaloud;

import android.content.Context;
import android.content.SharedPreferences;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

public class Tts {
    public static Tts active;
    public interface Ready { void onReady(); }
    private final Context context;
    private TextToSpeech tts;
    private boolean ready = false;
    private boolean initDone = false;
    private boolean dead = false;
    private String engineName = "";
    private final java.util.List<Ready> pending = new ArrayList<>();

    /** エンジンはアプリ全体で1つだけ使う。設定でエンジンが変わったら作り直す。 */
    public static synchronized Tts shared(Context context, Ready callback) {
        String engine = context.getApplicationContext()
                .getSharedPreferences("settings", Context.MODE_PRIVATE)
                .getString("engine", "");
        if (active != null && (active.dead || !engine.equals(active.engineName))) {
            active.shutdown();
            active = null;
        }
        if (active == null) {
            active = new Tts(context, callback);
            return active;
        }
        if (callback != null) {
            if (active.initDone) {
                new android.os.Handler(android.os.Looper.getMainLooper())
                        .post(callback::onReady);
            } else {
                active.pending.add(callback);
            }
        }
        return active;
    }

    private void toast(String msg) {
        new android.os.Handler(android.os.Looper.getMainLooper()).post(() ->
                android.widget.Toast.makeText(context, msg,
                        android.widget.Toast.LENGTH_LONG).show());
    }

    public Tts(Context context, Ready callback) {
        active = this;
        this.context = context.getApplicationContext();
        cleanupOldVoicevoxFiles(this.context);
        String engine = this.context.getSharedPreferences("settings",
                Context.MODE_PRIVATE).getString("engine", "");
        engineName = engine == null ? "" : engine;
        if (callback != null) pending.add(callback);
        TextToSpeech.OnInitListener listener = status -> {
            ready = status == TextToSpeech.SUCCESS;
            initDone = true;
            if (ready) {
                int lang = tts.setLanguage(Locale.JAPANESE);
                if (lang == TextToSpeech.LANG_MISSING_DATA
                        || lang == TextToSpeech.LANG_NOT_SUPPORTED) {
                    toast("日本語の声が見つかりません。音声エンジンの設定を確認してください");
                }
                tts.setAudioAttributes(new android.media.AudioAttributes.Builder()
                        .setUsage(android.media.AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY)
                        .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build());
                applySettings();
            } else {
                toast("音声エンジンを起動できませんでした");
            }
            java.util.List<Ready> cbs = new ArrayList<>(pending);
            pending.clear();
            for (Ready r : cbs) r.onReady();
        };
        if (engine != null && !engine.isEmpty()) {
            tts = new TextToSpeech(context, listener, engine);
        } else {
            tts = new TextToSpeech(context, listener);
        }
    }


    /** 旧版で展開したVOICEVOXのモデル・辞書（約160MB）を消す。無ければ何もしない。 */
    public static void cleanupOldVoicevoxFiles(final Context context) {
        final java.io.File dir = new java.io.File(context.getFilesDir(), "voicevox");
        if (!dir.exists()) return;
        new Thread(() -> deleteRecursively(dir), "cleanup-old-files").start();
    }

    private static void deleteRecursively(java.io.File f) {
        java.io.File[] children = f.listFiles();
        if (children != null) {
            for (java.io.File c : children) deleteRecursively(c);
        }
        f.delete();
    }

    public java.util.List<TextToSpeech.EngineInfo> engines() {
        return tts == null ? new ArrayList<>() : tts.getEngines();
    }

    public boolean isReady() { return ready; }

    public List<Voice> japaneseVoices() {
        List<Voice> out = new ArrayList<>();
        if (!ready || tts.getVoices() == null) return out;
        for (Voice v : tts.getVoices()) {
            if (v.getLocale() != null && "ja".equals(v.getLocale().getLanguage())) out.add(v);
        }
        Collections.sort(out, (a, b) -> a.getName().compareTo(b.getName()));
        return out;
    }

    public void applySettings() {
        if (!ready) return;
        SharedPreferences p = context.getSharedPreferences("settings", Context.MODE_PRIVATE);
        tts.setSpeechRate(p.getInt("rate", 100) / 100f);
        tts.setPitch(p.getInt("pitch", 100) / 100f);
        String name = p.getString("voice", "");
        if (name != null && !name.isEmpty() && !name.startsWith("voicevox:")) {
            for (Voice v : japaneseVoices()) {
                if (v.getName().equals(name)) { tts.setVoice(v); break; }
            }
        }
    }

    /** 読み上げる部品1つ分。枠表示は部品単位で移る。 */
    private final java.util.List<String> queue = new ArrayList<>();
    /** queueの各項目が、元の部品一覧の何番目か（枠表示用）。 */
    private final java.util.List<Integer> queueUnitIndex = new ArrayList<>();
    /** queueの各項目の前に空ける間（ミリ秒）。0は文の続きで間を空けない。 */
    private final java.util.List<Integer> queueGapMs = new ArrayList<>();
    private int queueIndex = 0;
    /** 止める・一時停止・次へで古い読み上げの完了通知を無視するための番号。 */
    private int session = 0;
    private volatile boolean paused = false;
    private volatile boolean speaking = false;
    public Runnable onStateChanged;
    public java.util.function.Consumer<String> onSentence;
    public java.util.function.IntConsumer onUnitIndex;

    public boolean isSpeaking() { return speaking && !paused; }
    public boolean isPaused() { return paused; }

    public String currentSentence() {
        return queueIndex < queue.size() ? queue.get(queueIndex) : "";
    }

    private String preprocess(String text) {
        SharedPreferences p = context.getSharedPreferences("settings", Context.MODE_PRIVATE);
        String out = text.replace("。", "\n").replace("、", " ")
                .replace("！", "\n").replace("？", "\n");
        if (p.getBoolean("skipUrl", true)) {
            out = out.replaceAll("https?://\\S+", " ");
        }
        if (p.getBoolean("skipSymbols", false)) {
            out = out.replaceAll("[#*_=\\[\\]{}<>|\\\\^~`]", " ");
        }
        String dict = p.getString("dictionary", "");
        if (dict != null) {
            for (String line : dict.split("\n")) {
                int eq = line.indexOf('=');
                if (eq > 0) {
                    out = out.replace(line.substring(0, eq).trim(),
                            line.substring(eq + 1).trim());
                }
            }
        }
        return out;
    }

    /** 長い文はエンジンの上限に収まる長さに割って積む。 */
    private void addQueue(String text, int unitIndex, int gap) {
        int max = 3000;
        try {
            int limit = TextToSpeech.getMaxSpeechInputLength();
            if (limit > 100) max = Math.min(max, limit - 10);
        } catch (Exception ignored) {}
        String rest = text;
        boolean first = true;
        while (rest.length() > max) {
            int cut = max;
            for (int i = max; i > max / 2; i--) {
                char c = rest.charAt(i - 1);
                if (c == '。' || c == '、' || c == ' ' || c == '\n') { cut = i; break; }
            }
            queueUnitIndex.add(unitIndex);
            queueGapMs.add(first ? gap : 0);
            queue.add(rest.substring(0, cut).trim());
            rest = rest.substring(cut).trim();
            first = false;
        }
        if (!rest.isEmpty()) {
            queueUnitIndex.add(unitIndex);
            queueGapMs.add(first ? gap : 0);
            queue.add(rest);
        }
    }

    public void speak(String rawText) {
        if (rawText == null || rawText.trim().isEmpty()) return;
        if (!ready) { toast("音声エンジンの準備ができていません"); return; }
        String text = preprocess(rawText);
        queue.clear();
        queueUnitIndex.clear();
        queueGapMs.clear();
        for (String s : text.split("(?<=。|！|？|\\n)")) {
            if (!s.trim().isEmpty()) {
                addQueue(s.trim(), queue.size(), queue.isEmpty() ? 0 : 250);
            }
        }
        if (queue.isEmpty()) addQueue(text, 0, 0);
        queueIndex = 0;
        paused = false;
        speaking = true;
        enqueueFrom(0);
        notifyState();
    }

    /** 文末の句読点で終わっているか。閉じ括弧や引用符が後ろに付いていてもよい。 */
    private static boolean endsSentence(String s) {
        int i = s.length() - 1;
        while (i >= 0 && "」』）)】〉》\"'”’ ".indexOf(s.charAt(i)) >= 0) i--;
        if (i < 0) return true;
        char c = s.charAt(i);
        return c == '。' || c == '！' || c == '？' || c == '!' || c == '?'
                || c == '…' || c == '‥';
    }

    public void speakUnits(java.util.List<String> rawUnits) {
        if (rawUnits == null || rawUnits.isEmpty()) return;
        if (!ready) { toast("音声エンジンの準備ができていません"); return; }
        queue.clear();
        queueUnitIndex.clear();
        queueGapMs.clear();
        // 部品ごとに読み上げを積むので、枠表示は今読んでいる部品へ移る。
        // 文の途中で分かれた部品（リンクや太字で割れた段落）は間を空けずに
        // 続けて読み、シェアボタン・見出し・メニューのような独立した短い
        // 部品の前では短い間を空けて区切る。
        String prevRaw = null;
        int groupChars = 0;
        int groupUnits = 0;
        for (int i = 0; i < rawUnits.size(); i++) {
            String raw = rawUnits.get(i) == null ? "" : rawUnits.get(i).trim();
            if (raw.isEmpty()) continue;
            String t = preprocess(raw).trim();
            if (t.isEmpty()) continue;
            int gap;
            if (prevRaw == null) {
                gap = 0;
            } else if (endsSentence(prevRaw)) {
                gap = 350;
            } else if (groupChars < 15) {
                // 前が短い独立部品（シェアボタン・見出し等）なら区切る
                gap = 350;
            } else {
                // 長い文の続きなので間を空けない
                gap = 0;
            }
            if (gap > 0 || prevRaw == null) {
                groupChars = raw.length();
                groupUnits = 1;
            } else {
                groupChars += raw.length();
                groupUnits++;
                if (groupChars >= 200 || groupUnits >= 8) {
                    // 長く続いたら次は区切り直す（ただし間は空けない）
                    groupChars = raw.length();
                    groupUnits = 1;
                }
            }
            addQueue(t, i, gap);
            prevRaw = raw;
        }
        if (queue.isEmpty()) return;
        queueIndex = 0;
        paused = false;
        speaking = true;
        enqueueFrom(0);
        notifyState();
    }

    /** start番目の部品から最後まで、間を挟みながら順に積む。 */
    private void enqueueFrom(final int start) {
        if (start >= queue.size()) {
            speaking = false;
            paused = false;
            notifyState();
            return;
        }
        applySettings();
        final int mySession = ++session;
        SharedPreferences p = context.getSharedPreferences("settings", Context.MODE_PRIVATE);
        boolean longPause = p.getBoolean("longPause", false);
        tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
            private int indexOf(String id) {
                if (id == null || !id.startsWith("u" + mySession + "_")) return -1;
                try { return Integer.parseInt(id.substring(id.indexOf('_') + 1)); }
                catch (Exception e) { return -1; }
            }
            @Override public void onStart(String id) {
                int idx = indexOf(id);
                if (idx < 0 || mySession != session || !speaking) return;
                queueIndex = idx;
                final int unit = idx < queueUnitIndex.size() ? queueUnitIndex.get(idx) : idx;
                final String sentence = queue.get(idx);
                new android.os.Handler(android.os.Looper.getMainLooper()).post(() -> {
                    if (onUnitIndex != null) onUnitIndex.accept(unit);
                    if (onSentence != null) onSentence.accept(sentence);
                    showNotification();
                });
            }
            @Override public void onDone(String id) {
                int idx = indexOf(id);
                if (idx < 0 || mySession != session) return;
                if (idx >= queue.size() - 1 && speaking && !paused) {
                    speaking = false;
                    paused = false;
                    notifyState();
                }
            }
            @Override public void onError(String id) {
                int idx = indexOf(id);
                if (idx < 0 || mySession != session) return;
                if (idx >= queue.size() - 1 && speaking && !paused) {
                    speaking = false;
                    paused = false;
                    notifyState();
                }
            }
        });
        boolean first = true;
        for (int i = start; i < queue.size(); i++) {
            int gap = queueGapMs.get(i);
            if (longPause && gap > 0) gap = Math.max(gap, 700);
            if (first) {
                tts.playSilentUtterance(700, TextToSpeech.QUEUE_FLUSH, "lead");
                int r = tts.speak("、" + queue.get(i), TextToSpeech.QUEUE_ADD, null,
                        "u" + mySession + "_" + i);
                if (r == TextToSpeech.ERROR) {
                    toast("読み上げを開始できませんでした");
                    speaking = false;
                    paused = false;
                    notifyState();
                    return;
                }
                first = false;
            } else {
                if (gap > 0) {
                    tts.playSilentUtterance(gap, TextToSpeech.QUEUE_ADD,
                            "gap" + mySession + "_" + i);
                }
                tts.speak(queue.get(i), TextToSpeech.QUEUE_ADD, null,
                        "u" + mySession + "_" + i);
            }
        }
        queueIndex = start;
    }

    public void pause() {
        if (!speaking || paused) return;
        paused = true;
        session++;
        if (tts != null) tts.stop();
        notifyState();
    }

    public void resume() {
        if (!speaking || !paused) return;
        paused = false;
        enqueueFrom(queueIndex);
        notifyState();
    }

    public void skip(int delta) {
        if (!speaking || queue.isEmpty()) return;
        int target = queueIndex;
        if (delta > 0) {
            // 次の区切り（間を空ける部品）へ進む
            target = queue.size() - 1;
            for (int i = queueIndex + 1; i < queue.size(); i++) {
                if (queueGapMs.get(i) > 0) { target = i; break; }
            }
        } else if (delta < 0) {
            // 今の区切りの先頭、既に先頭なら前の区切りの先頭へ戻る
            int head = queueIndex;
            while (head > 0 && queueGapMs.get(head) == 0) head--;
            if (head == queueIndex && head > 0) {
                head--;
                while (head > 0 && queueGapMs.get(head) == 0) head--;
            }
            target = head;
        }
        queueIndex = target;
        paused = false;
        session++;
        if (tts != null) tts.stop();
        enqueueFrom(target);
        notifyState();
    }

    private android.os.Handler timerHandler;
    private Runnable timerRunnable;

    private void showNotification() {
        try {
            android.app.NotificationManager nm = (android.app.NotificationManager)
                    context.getSystemService(Context.NOTIFICATION_SERVICE);
            if (android.os.Build.VERSION.SDK_INT >= 26) {
                nm.createNotificationChannel(new android.app.NotificationChannel(
                        "read", "読み上げ", android.app.NotificationManager.IMPORTANCE_LOW));
            }
            if (!speaking) { nm.cancel(7); return; }
            java.util.function.Function<String, android.app.PendingIntent> pi = action ->
                    android.app.PendingIntent.getBroadcast(context, action.hashCode(),
                            new android.content.Intent(action).setPackage(context.getPackageName()),
                            android.app.PendingIntent.FLAG_UPDATE_CURRENT
                                    | android.app.PendingIntent.FLAG_IMMUTABLE);
            android.app.Notification n = new android.app.Notification.Builder(context, "read")
                    .setContentTitle("読み上げ")
                    .setContentText(paused ? "一時停止中" : "読み上げ中")
                    .setVisibility(android.app.Notification.VISIBILITY_SECRET)
                    .setShowWhen(false)
                    .setSmallIcon(android.R.drawable.ic_media_play)
                    .setOngoing(true)
                    .addAction(new android.app.Notification.Action.Builder(null,
                            paused ? "再開" : "一時停止",
                            pi.apply("com.workbenchnote.readaloud.PAUSE")).build())
                    .addAction(new android.app.Notification.Action.Builder(null, "次へ",
                            pi.apply("com.workbenchnote.readaloud.NEXT")).build())
                    .addAction(new android.app.Notification.Action.Builder(null, "止める",
                            pi.apply("com.workbenchnote.readaloud.STOP")).build())
                    .build();
            nm.notify(7, n);
        } catch (Exception ignored) {}
    }

    private void notifyState() {
        showNotification();
        if (onStateChanged != null) {
            new android.os.Handler(android.os.Looper.getMainLooper())
                    .post(onStateChanged);
        }
    }

    public void stop() {
        speaking = false;
        paused = false;
        session++;
        queue.clear();
        queueUnitIndex.clear();
        queueGapMs.clear();
        if (tts != null) tts.stop();
        notifyState();
    }

    public void shutdown() {
        dead = true;
        ready = false;
        speaking = false;
        paused = false;
        if (active == this) active = null;
        if (tts != null) { tts.stop(); tts.shutdown(); }
    }
}
EOF_4
cat > src/com/workbenchnote/readaloud/AccessService.java <<'EOF_5'
package com.workbenchnote.readaloud;

import android.accessibilityservice.AccessibilityService;
import android.content.Context;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.os.Build;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;

import java.util.ArrayList;
import java.util.List;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

public class AccessService extends AccessibilityService {
    public static AccessService instance;
    private Tts tts;
    private String selectedText = "";
    private long selectedAt = 0;
    private WindowManager wm;
    private TextView button;
    private android.view.View highlight;
    private final java.util.List<Rect> highlightRects = new ArrayList<>();
    private final java.util.List<String> highlightTexts = new ArrayList<>();
    private String currentSentenceKey = null;
    private int currentUnitIndex = -1;
    private long lastScrollRefresh = 0;
    private final android.os.Handler refreshHandler =
            new android.os.Handler(android.os.Looper.getMainLooper());
    private boolean refreshScheduled = false;
    private WindowManager.LayoutParams params;

    @Override
    protected void onServiceConnected() {
        instance = this;
        Tts.cleanupOldVoicevoxFiles(this);
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        showButton();
    }

    private void registerButton() {
        try {
            getAccessibilityButtonController().registerAccessibilityButtonCallback(
                    new android.accessibilityservice.AccessibilityButtonController.AccessibilityButtonCallback() {
                        @Override
                        public void onClicked(
                                android.accessibilityservice.AccessibilityButtonController controller) {
                            startSelection();
                        }
                    });
        } catch (Exception ignored) {}
    }

    private int dp(int v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    private void clampButtonParams() {
        if (params == null) return;
        int sw = getResources().getDisplayMetrics().widthPixels;
        int sh = getResources().getDisplayMetrics().heightPixels;
        params.x = Math.max(0, Math.min(params.x, Math.max(0, sw - dp(48))));
        params.y = Math.max(0, Math.min(params.y, Math.max(0, sh - dp(48))));
    }

    private void showButton() {
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        if (button != null && button.getParent() != null) {
            clampButtonParams();
            try { wm.updateViewLayout(button, params); } catch (Exception ignored) {}
            return;
        }
        button = new TextView(this) {
            @Override
            protected void onDraw(Canvas canvas) {
                super.onDraw(canvas);
                Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
                android.content.SharedPreferences sp =
                        getSharedPreferences("settings", MODE_PRIVATE);
                int sc = sp.getInt("speakerColor", Color.rgb(242, 242, 242));
                paint.setColor(Color.argb(Math.max(40, sp.getInt("speakerAlpha", 255)),
                        Color.red(sc), Color.green(sc), Color.blue(sc)));
                float w = getWidth(), h = getHeight();
                float cx = w * 0.5f, cy = h * 0.5f, s = dp(15);
                canvas.drawRect(cx - s * 0.45f, cy - s * 0.18f,
                        cx - s * 0.18f, cy + s * 0.18f, paint);
                android.graphics.Path path = new android.graphics.Path();
                path.moveTo(cx - s * 0.18f, cy - s * 0.18f);
                path.lineTo(cx + s * 0.12f, cy - s * 0.45f);
                path.lineTo(cx + s * 0.12f, cy + s * 0.45f);
                path.lineTo(cx - s * 0.18f, cy + s * 0.18f);
                path.close();
                canvas.drawPath(path, paint);
                paint.setStyle(Paint.Style.STROKE);
                paint.setStrokeWidth(s * 0.10f);
                paint.setStrokeCap(Paint.Cap.ROUND);
                for (int i = 0; i < 2; i++) {
                    float r = s * (0.30f + i * 0.22f);
                    android.graphics.RectF oval = new android.graphics.RectF(
                            cx + s * 0.05f, cy - r, cx + s * 0.05f + 1.4f * r, cy + r);
                    canvas.drawArc(oval, -52, 104, false, paint);
                }
            }
        };
        int type = Build.VERSION.SDK_INT >= 26
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        params = new WindowManager.LayoutParams(dp(48), dp(48), type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.BOTTOM | Gravity.END;
        android.content.SharedPreferences bprefs =
                getSharedPreferences("settings", MODE_PRIVATE);
        params.x = bprefs.getInt("buttonX", dp(6));
        params.y = bprefs.getInt("buttonY", dp(0));
        clampButtonParams();
        button.setContentDescription("読み上げ");
        button.setOnTouchListener(new View.OnTouchListener() {
            private int startX, startY;
            private float touchX, touchY;
            private long downTime;
            private boolean moved;
            private boolean longPressed;
            private final android.os.Handler longHandler =
                    new android.os.Handler(android.os.Looper.getMainLooper());
            private final Runnable longRunnable = () -> {
                if (!moved) {
                    longPressed = true;
                    android.content.Intent intent =
                            new android.content.Intent(AccessService.this, MainActivity.class);
                    intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK);
                    startActivity(intent);
                }
            };
            @Override
            public boolean onTouch(View v, MotionEvent e) {
                if (e.getAction() == MotionEvent.ACTION_DOWN) {
                    startX = params.x; startY = params.y;
                    touchX = e.getRawX(); touchY = e.getRawY();
                    downTime = System.currentTimeMillis();
                    moved = false;
                    longPressed = false;
                    longHandler.postDelayed(longRunnable, 600);
                    return true;
                }
                if (e.getAction() == MotionEvent.ACTION_MOVE) {
                    if (System.currentTimeMillis() - downTime < 400) return true;
                    int dx = Math.round(e.getRawX() - touchX);
                    int dy = Math.round(e.getRawY() - touchY);
                    if (Math.abs(dx) > dp(8) || Math.abs(dy) > dp(8)) {
                        moved = true;
                        longHandler.removeCallbacks(longRunnable);
                    }
                    if (moved) {
                        params.x = startX - dx;
                        params.y = startY - dy;
                        clampButtonParams();
                        wm.updateViewLayout(button, params);
                    }
                    return true;
                }
                if (e.getAction() == MotionEvent.ACTION_CANCEL) {
                    longHandler.removeCallbacks(longRunnable);
                    moved = false;
                    longPressed = false;
                    return true;
                }
                if (e.getAction() == MotionEvent.ACTION_UP) {
                    longHandler.removeCallbacks(longRunnable);
                    if (longPressed) {
                        // 設定画面を開いたので何もしない
                    } else if (moved) {
                        getSharedPreferences("settings", MODE_PRIVATE).edit()
                                .putInt("buttonX", params.x)
                                .putInt("buttonY", params.y).apply();
                    } else if (System.currentTimeMillis() - downTime <= 400) {
                        startSelection();
                    }
                    return true;
                }
                return false;
            }
        });
        try {
            wm.addView(button, params);
        } catch (Exception e) {
            Toast.makeText(this, "アイコン表示には「他のアプリの上に表示」の許可が必要です", Toast.LENGTH_LONG).show();
        }
    }


    private View selectionView;
    private View barView;

    public void startSelectionPublic() { startSelection(); }

    private void startSelection() {
        if (selectionView != null) { endSelection(); return; }
        selectionView = new View(this) {
            private float sx, sy, cx, cy;
            private boolean dragging = false;
            private final Paint paint = new Paint();
            {
                paint.setColor(Color.argb(70, 37, 99, 235));
                paint.setStyle(Paint.Style.FILL);
            }
            @Override
            protected void onDraw(Canvas canvas) {
                super.onDraw(canvas);
                if (dragging) {
                    float l = Math.min(sx, cx), tp = Math.min(sy, cy);
                    float r = Math.max(sx, cx), b = Math.max(sy, cy);
                    canvas.drawRect(l, tp, r, b, paint);
                    Paint border = new Paint();
                    border.setColor(Color.rgb(255, 196, 0));
                    border.setStyle(Paint.Style.STROKE);
                    border.setStrokeWidth(8f);
                    canvas.drawRect(l, tp, r, b, border);
                }
            }
            @Override
            public boolean onTouchEvent(MotionEvent e) {
                if (e.getAction() == MotionEvent.ACTION_DOWN) {
                    sx = cx = e.getRawX();
                    sy = cy = e.getRawY();
                    dragging = true;
                    invalidate();
                    return true;
                }
                if (e.getAction() == MotionEvent.ACTION_MOVE) {
                    cx = e.getRawX();
                    cy = e.getRawY();
                    invalidate();
                    return true;
                }
                if (e.getAction() == MotionEvent.ACTION_UP) {
                    Rect rect = new Rect(
                            (int) Math.min(sx, cx), (int) Math.min(sy, cy),
                            (int) Math.max(sx, cx), (int) Math.max(sy, cy));
                    hideSelectionOnly();
                    readInRect(rect);
                    return true;
                }
                return false;
            }
        };
        selectionView.setBackgroundColor(Color.argb(110, 0, 0, 0));
        int type = Build.VERSION.SDK_INT >= 26
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams sp = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT, type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT);
        try {
            wm.addView(selectionView, sp);
            showBar();
        } catch (Exception e) {
            selectionView = null;
            Toast.makeText(this, "選択画面を出せませんでした: " + e.getMessage(),
                    Toast.LENGTH_LONG).show();
        }
    }

    private void hideSelectionOnly() {
        if (selectionView != null && selectionView.getParent() != null) {
            wm.removeView(selectionView);
        }
        selectionView = null;
    }

    private void endSelection() {
        if (selectionView != null && selectionView.getParent() != null) {
            wm.removeView(selectionView);
        }
        selectionView = null;
        hideBar();
    }

    private Button playButton;

    private void showBar() {
        if (barView != null) { updatePlayButton(); return; }
        LinearLayout bar = new LinearLayout(this);
        bar.setOrientation(LinearLayout.HORIZONTAL);
        bar.setPadding(0, 0, 0, 0);
        Button rewind = barButton(bar, "\u23EE");
        rewind.setContentDescription("前へ");
        rewind.setOnClickListener(v -> { if (tts != null) tts.skip(-1); });
        playButton = barButton(bar, "\u25B6");
        playButton.setContentDescription("再生・一時停止");
        playButton.setOnClickListener(v -> onPlayPressed());
        Button next = barButton(bar, "\u23ED");
        next.setContentDescription("次へ");
        next.setOnClickListener(v -> { if (tts != null) tts.skip(1); });
        Button close = barButton(bar, "\u2715");
        close.setContentDescription("閉じる");
        close.setOnClickListener(v -> {
            if (tts != null) tts.stop();
            endSelection();
        });
        barView = bar;
        int type = Build.VERSION.SDK_INT >= 26
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams bp = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT, type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT);
        int screenW = getResources().getDisplayMetrics().widthPixels;
        int buttonX = params != null ? params.x : dp(6);
        bp.y = params != null ? params.y : dp(0);
        int barW = dp(224);
        if (buttonX > screenW / 2) {
            // 左側: 巻き戻しがスピーカーのあった場所に来る
            bp.gravity = Gravity.BOTTOM | Gravity.START;
            bp.x = Math.max(0, Math.min(screenW - buttonX - dp(48), screenW - barW));
        } else {
            // 右側: ✕がスピーカーのあった場所に来る
            bp.gravity = Gravity.BOTTOM | Gravity.END;
            bp.x = Math.max(0, Math.min(buttonX, screenW - barW));
        }
        if (button != null) button.setVisibility(View.GONE);
        try { wm.addView(barView, bp); } catch (Exception e) { barView = null; }
        updatePlayButton();
    }

    private void onPlayPressed() {
        if (tts != null && tts.isSpeaking()) {
            tts.pause();
        } else if (tts != null && tts.isPaused()) {
            tts.resume();
        } else {
            hideSelectionOnly();
            readInRect(new Rect(0, 0, 100000, 100000));
        }
        updatePlayButton();
    }

    private void updatePlayButton() {
        if (playButton == null) return;
        boolean speaking = tts != null && tts.isSpeaking();
        playButton.setText(speaking ? "\u23F8" : "\u25B6");
    }

    private Button barButton(LinearLayout bar, String label) {
        Button b = new Button(this);
        b.setText(label);
        b.setTextSize(18);
        android.content.SharedPreferences bprefs2 =
                getSharedPreferences("settings", MODE_PRIVATE);
        int ic = bprefs2.getInt("iconColor", Color.WHITE);
        b.setTextColor(Color.argb(Math.max(40, bprefs2.getInt("iconAlpha", 255)),
                Color.red(ic), Color.green(ic), Color.blue(ic)));
        b.setBackgroundColor(Color.TRANSPARENT);
        b.setMinWidth(dp(48));
        b.setMinimumWidth(dp(48));
        b.setMinHeight(dp(48));
        b.setMinimumHeight(dp(48));
        b.setPadding(0, 0, 0, 0);
        b.setShadowLayer(6f, 2f, 2f, Color.BLACK);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(dp(4), 0, dp(4), 0);
        bar.addView(b, lp);
        return b;
    }

    private void hideBar() {
        if (barView != null && barView.getParent() != null) wm.removeView(barView);
        barView = null;
        if (button != null) button.setVisibility(View.VISIBLE);
    }

    private void readInRect(Rect rect) {
        List<String> texts = new ArrayList<>();
        highlightRects.clear();
        highlightTexts.clear();
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root != null) collectText(root, rect, texts, new java.util.HashSet<>(texts));
        if (texts.isEmpty()) {
            try {
                for (android.view.accessibility.AccessibilityWindowInfo win : getWindows()) {
                    AccessibilityNodeInfo r = win.getRoot();
                    if (r != null && r != root) collectText(r, rect, texts, new java.util.HashSet<>(texts));
                }
            } catch (Exception ignored) {}
        }
        if (texts.isEmpty()) {
            // クリップボードは読まない。小さくタップした時だけ、
            // 直前に選択した文字（パスワード欄以外）があればそれを読む。
            boolean tiny = rect.width() < dp(24) && rect.height() < dp(24);
            boolean fresh = System.currentTimeMillis() - selectedAt < 60000;
            if (tiny && fresh && selectedText != null
                    && !selectedText.trim().isEmpty()) {
                String text = selectedText;
                selectedText = "";
                speakText(text);
            } else {
                hideBar();
                Toast.makeText(this, "読める文字がありませんでした",
                        Toast.LENGTH_SHORT).show();
            }
            return;
        }
        speakUnits(texts);
    }

    private void collectText(AccessibilityNodeInfo node, Rect rect, List<String> out,
            java.util.Set<String> seen) {
        if (node.isPassword()) return;
        Rect bounds = new Rect();
        node.getBoundsInScreen(bounds);
        if (Rect.intersects(bounds, rect)) {
            CharSequence text = node.getText();
            if (text == null || text.length() == 0) text = node.getContentDescription();
            if ((text == null || text.length() == 0)
                    && android.os.Build.VERSION.SDK_INT >= 30) {
                text = node.getStateDescription();
            }
            if ((text == null || text.length() == 0)
                    && android.os.Build.VERSION.SDK_INT >= 26) {
                text = node.getHintText();
            }
            if (text != null && text.toString().trim().length() > 0) {
                String s = text.toString().trim();
                if (seen.add(s)) { out.add(s); highlightRects.add(new Rect(bounds)); highlightTexts.add(s); }
            }
        }
        for (int i = 0; i < node.getChildCount(); i++) {
            AccessibilityNodeInfo child = node.getChild(i);
            if (child != null) {
                collectText(child, rect, out, seen);
                child.recycle();
            }
        }
    }

    private void speakUnits(java.util.List<String> texts) {
        final java.util.List<String> units = new ArrayList<>(texts);
        if (tts == null) {
            tts = Tts.shared(this, () -> { tts.speakUnits(units); updatePlayButton(); });
        } else {
            tts.speakUnits(units);
        }
        tts.onStateChanged = () -> {
            updatePlayButton();
            if (tts != null && !tts.isSpeaking() && !tts.isPaused()) { hideBar(); hideHighlight(); }
        };
        tts.onUnitIndex = idx -> {
            if (idx >= 0 && idx < highlightRects.size()) {
                currentUnitIndex = idx;
                currentSentenceKey = highlightTexts.get(idx).replaceAll("[\\s。、「」]", "");
                Rect fresh = findRectOnScreen(highlightTexts.get(idx));
                showHighlight(fresh != null ? fresh : highlightRects.get(idx));
            }
        };
        tts.onSentence = null;
        showBar();
        updatePlayButton();
    }

    private void speakText(String text) {
        if (tts == null) {
            tts = Tts.shared(this, () -> { tts.speak(text); updatePlayButton(); });
        } else {
            tts.speak(text);
        }
        tts.onStateChanged = () -> {
            updatePlayButton();
            if (tts != null && !tts.isSpeaking() && !tts.isPaused()) { hideBar(); hideHighlight(); }
        };
        tts.onUnitIndex = null;
        tts.onSentence = sentence -> {
            String key = sentence.replaceAll("[\\s。、「」]", "");
            currentSentenceKey = key;
            int found = -1;
            for (int i = 0; i < highlightTexts.size(); i++) {
                String nodeText = highlightTexts.get(i).replaceAll("[\\s。、「」]", "");
                if (key.length() > 3 && nodeText.contains(key.substring(0, Math.min(12, key.length())))) {
                    found = i;
                    break;
                }
            }
            if (found >= 0) showHighlight(highlightRects.get(found));
            else refreshHighlightFromScreen();
        };
        showBar();
        updatePlayButton();
    }

    private Rect findRectOnScreen(String exactText) {
        java.util.List<String> texts = new ArrayList<>();
        java.util.List<String> savedT = new ArrayList<>(highlightTexts);
        java.util.List<Rect> savedR = new ArrayList<>(highlightRects);
        highlightTexts.clear(); highlightRects.clear();
        Rect full = new Rect(0, 0, 100000, 100000);
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root != null) collectText(root, full, texts, new java.util.HashSet<>());
        Rect hit = null;
        for (int i = 0; i < highlightTexts.size(); i++) {
            if (highlightTexts.get(i).equals(exactText)) { hit = highlightRects.get(i); break; }
        }
        highlightTexts.clear(); highlightTexts.addAll(savedT);
        highlightRects.clear(); highlightRects.addAll(savedR);
        return hit;
    }

    private void refreshHighlightFromScreen() {
        if (currentSentenceKey == null || currentSentenceKey.length() <= 3) return;
        java.util.List<String> texts = new ArrayList<>();
        java.util.List<String> savedT = new ArrayList<>(highlightTexts);
        java.util.List<Rect> savedR = new ArrayList<>(highlightRects);
        highlightTexts.clear(); highlightRects.clear();
        Rect full = new Rect(0, 0, 100000, 100000);
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root != null) collectText(root, full, texts, new java.util.HashSet<>());
        String probe = currentSentenceKey.substring(0, Math.min(12, currentSentenceKey.length()));
        Rect hit = null;
        for (int i = 0; i < highlightTexts.size(); i++) {
            String nodeText = highlightTexts.get(i).replaceAll("[\\s。、「」]", "");
            if (nodeText.contains(probe)) { hit = highlightRects.get(i); break; }
        }
        highlightTexts.clear(); highlightTexts.addAll(savedT);
        highlightRects.clear(); highlightRects.addAll(savedR);
        if (hit != null) showHighlight(hit);
    }

    private void showHighlight(Rect r) {
        if (highlight != null && highlight.getParent() != null) {
            WindowManager.LayoutParams lp = (WindowManager.LayoutParams) highlight.getLayoutParams();
            lp.width = Math.max(1, r.width());
            lp.height = Math.max(1, r.height());
            lp.x = r.left; lp.y = r.top;
            try { wm.updateViewLayout(highlight, lp); return; } catch (Exception ignored) {}
        }
        android.view.View v = new android.view.View(this);
        android.graphics.drawable.GradientDrawable bg =
                new android.graphics.drawable.GradientDrawable();
        bg.setColor(Color.argb(70, 255, 196, 0));
        bg.setStroke(dp(3), Color.rgb(232, 72, 12));
        bg.setCornerRadius(dp(6));
        v.setBackground(bg);
        int type = Build.VERSION.SDK_INT >= 26
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                Math.max(1, r.width()), Math.max(1, r.height()), type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.TOP | Gravity.START;
        lp.x = r.left; lp.y = r.top;
        try { wm.addView(v, lp); highlight = v; } catch (Exception e) { highlight = null; }
    }

    private void hideHighlight() {
        if (highlight != null && highlight.getParent() != null) wm.removeView(highlight);
        highlight = null;
    }


    // 枠の追随は間引く。広告・動画で画面内容が頻繁に変わるページでも
    // メインスレッドを塞がず、ボタンのタップを処理できるようにするため。
    private void scheduleRefreshHighlight() {
        if (refreshScheduled) return;
        refreshScheduled = true;
        long wait = Math.max(0, 500 - (System.currentTimeMillis() - lastScrollRefresh));
        refreshHandler.postDelayed(() -> {
            refreshScheduled = false;
            lastScrollRefresh = System.currentTimeMillis();
            if (highlight != null && currentSentenceKey != null
                    && currentSentenceKey.length() > 3) {
                refreshHighlightFromScreen();
            }
        }, wait);
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        int et = event.getEventType();
        if ((et == AccessibilityEvent.TYPE_VIEW_SCROLLED
                || et == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED)
                && highlight != null && currentSentenceKey != null
                && currentSentenceKey.length() > 3) {
            scheduleRefreshHighlight();
        }
        if (event.getEventType() == AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED) {
            try {
                AccessibilityNodeInfo src = event.getSource();
                boolean password = src != null && src.isPassword();
                if (src != null) src.recycle();
                CharSequence text = event.getText().isEmpty() ? null : event.getText().get(0);
                int from = event.getFromIndex();
                int to = event.getToIndex();
                if (password) {
                    selectedText = "";
                    selectedAt = 0;
                } else if (text != null && from >= 0 && to > from && to <= text.length()) {
                    String sel = text.subSequence(from, to).toString();
                    // 伏せ字だけの選択は保存しない
                    if (sel.replaceAll("[\\u2022\\u25CF*\\s]", "").isEmpty()) {
                        selectedText = "";
                        selectedAt = 0;
                    } else {
                        selectedText = sel;
                        selectedAt = System.currentTimeMillis();
                    }
                } else {
                    selectedText = "";
                    selectedAt = 0;
                }
            } catch (Exception ignored) {}
        }
    }

    @Override
    public void onInterrupt() {
        if (tts != null) tts.stop();
    }

    private void cleanupViews() {
        refreshHandler.removeCallbacksAndMessages(null);
        refreshScheduled = false;
        selectedText = "";
        selectedAt = 0;
        try { endSelection(); } catch (Exception ignored) {}
        try { hideHighlight(); } catch (Exception ignored) {}
        if (button != null && button.getParent() != null && wm != null) {
            try { wm.removeView(button); } catch (Exception ignored) {}
        }
        button = null;
        barView = null;
        selectionView = null;
        highlight = null;
        if (instance == this) instance = null;
    }

    @Override
    public void onConfigurationChanged(android.content.res.Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        clampButtonParams();
        if (button != null && button.getParent() != null && wm != null) {
            try { wm.updateViewLayout(button, params); } catch (Exception ignored) {}
        }
    }

    @Override
    public boolean onUnbind(android.content.Intent intent) {
        if (tts != null) tts.stop();
        cleanupViews();
        return super.onUnbind(intent);
    }

    @Override
    public void onDestroy() {
        if (tts != null) tts.stop();
        cleanupViews();
        super.onDestroy();
    }
}
EOF_5
cat > src/com/workbenchnote/readaloud/ReadTileService.java <<'EOF_6'
package com.workbenchnote.readaloud;

import android.service.quicksettings.TileService;
import android.widget.Toast;

public class ReadTileService extends TileService {
    @Override
    public void onClick() {
        super.onClick();
        if (AccessService.instance != null) {
            AccessService.instance.startSelectionPublic();
        } else {
            Toast.makeText(this, "先に「読み上げ」のユーザー補助をオンにしてください",
                    Toast.LENGTH_LONG).show();
        }
    }
}
EOF_6
cat > src/com/workbenchnote/readaloud/ControlReceiver.java <<'EOF_7'
package com.workbenchnote.readaloud;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public class ControlReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        Tts t = Tts.active;
        if (t == null) return;
        String a = intent.getAction();
        if ("com.workbenchnote.readaloud.PAUSE".equals(a)) {
            if (t.isPaused()) t.resume(); else t.pause();
        } else if ("com.workbenchnote.readaloud.STOP".equals(a)) {
            t.stop();
        } else if ("com.workbenchnote.readaloud.NEXT".equals(a)) {
            t.skip(1);
        }
    }
}
EOF_7
cat > res/xml/access_config.xml <<'EOF_8'
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeViewTextSelectionChanged|typeWindowContentChanged"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagRetrieveInteractiveWindows"
    android:canRetrieveWindowContent="true"
    android:description="@string/access_desc"
    android:notificationTimeout="100" />
EOF_8
python3 -c 'import base64,pathlib; data="""iVBORw0KGgoAAAANSUhEUgAAAgAAAAIACAIAAAB7GkOtAAAN5ElEQVR4nO3d7Y0VRxqG4WFFCDgE
JgmiQRAWEtE4CVIYcmB/HMkeY89Mn+76eKue6/qx2pV27UMjPXdXHXb87uOXpwcA8vxv9gcAYA4B
AAglAAChBAAglAAAhBIAgFACABBKAABCCQBAKAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJAEAo
AQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkAQCgBAAglAAChBAAglAAAhBIAgFACABBKAABCCQBA
KAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJAEAoAQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkA
QCgBAAglAAChBAAglAAAhBIAgFACABBKAABCCQBAKAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJ
AEAoAQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkAQCgBAAglAAChBAAglAAAhBIAgFACABBKAABC
CQBAKAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJAEAoAQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAA
QgkAQCgBAAglAAChBAAglAAAhBIAgFACABBKAABCCQBAKAEACCUAAKEEACCUAACEEgCAUAIAEEoA
AEIJAEAoAQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkAQCgBAAglAAChBAAglAAAhBIAgFACABBK
AABCCQBAKAGAbf349mH2R6A0AYA9WX/e9H72BwAaM/0c5AQAW7H+HCcAsA/rz11cAcEOTD8nOAHA
8qw/5wgArM36c5orIFiV6eciJwBYkvXnOgGA9Vh/mnAFBCsx/TTkBADLsP60JQCwButPc66AoDrT
TydOAFCa9acfAYC6rD9duQKCikw/AzgBQDnWnzEEAGqx/gzjCgiqMP0M5gQAJVh/xhMAmM/6M4Ur
IJjJ9DOREwBMY/2ZSwBgDuvPdK6AYDTTTxFOADCU9acOAYBxrD+luAKCEUw/BTkBQHfWn5oEAPqy
/pTlCgh6iZr+H5//ePz+NPtTcB8nAOgibf1v/3r7N6xCAKC9wPV/6T9SmSsgaClq+h9emHvXQatw
AoBm0tb/Fa6DliAA0Ebg+r858RpQnCsguCpw+h8Oj7vroMqcAOCSzPW/i3NAWQIA58Wu/72brgE1
uQKCM2Kn/+Hsmt/+V66DSnECgLslr/9FjgKlCADcJ3z9ry+4BtThCgiOCp/+h3bb7Y8GFeEEAIdY
/7Zv7s4BFQgAvM3696AB07kCgteY/ptOY+0uaC4nAHiR9b/p+qruHDCRAMB/s/5szxUQ/M70Pzfg
Dd1F0CxOAPAP1v+5YfczLoKmEAD4m/WfSAPGcwUEDw+mvwZ3QYM5AYD1f9Hj96fBi+wcMJIAkM76
v8lb+a4EgFw/vn2w/geNbIBDwDACQCjTf6+R10EaMIYAkMj6n6YBO/GngMhi+q97/P5knfcgACUs
ukqPX3/O/gj3WfQ5FzSmAf5UaG/vPn7xfOfYbIzqx2CzB35Q19+XMecADehHACbYeIlqZmDjB/6m
3r8jGrA0V0BDbb9Et19gqQxs/8zn8n3A0vwpoHFylqjOr7TOJ9nYgNdzjenECWCEwBmafhQIfOYT
OQcsygmgu+QlmvVrT37ms/Q+BwhMDwLQlyUa/wQ881k0YDkC0JEluhn2HPxsn+n8cZ21CEAvlui5
AU/DA7/Xj89/9Hin7toAh4C2BIAdWP97/bWkJjWZAHRhj/6t0zNx7XPCb6PfvAEOAasQgPbs0Uua
PxmPupXm10EasAQBYFXW/5xX1nOhBtCEADRmlV7X5Pm49jntzYlf5eV6lc9ZnACwGNN/2sHRbLit
DgHFCUBLtumIK0/JEx5jiQY4BFznZwGxBtN/0b1z6R/GksAJgAVY/4vOvSy3esV2CChLAKjO+k9U
vwFcIQDN2KnjDj4rf9qniYsj7i17YwJAUaa/iSbz3eQv0ukQoE9XCAAVWf8tuQiqRgCoxbVPS3++
a/VXqvyiXfmzFScAFGL6W2q3/jeVL4I4RwCowvq31Hr9b7xrb0YAmM+1T5QehwBlOkcAmMz0t9fn
9f/G1O5EAJjJ+rfXc/1vrjfAIaAIPwuIOUw/TOcEAHv59GvA38Tr9h4EALazQgPcAlUgALCjIQ1g
dQIAm/r0q3cGCh4CuIsAwM6MLK8QANhc1wZUu3av9nmKEwDYX9lzQNkPFkIAgEu8dK9LACBC2Xft
5h9MkI4TAEjhH87ObwQAgpQ9BzCFAACEEgDIUvAfzu5cMosAQJztB9d3EgcJAEAoAYBE1X4Y5/aH
kpoEACCUAEAoL90IANBMnW9f63ySygQAcjkEhBMAoAQ1Gk8AAEIJAETzwziTCQBAKAEACCUAkM63
r7EEANiTbyPeJABAFc4igwkA0JhX71UIAEAoAQDcvYQSAIBQAgAQSgAAQgkAQCgBAAglAAChBAAg
lAAAhBIAgFACABBKAABCCQBAKAEA/ADnUAIAEEoAgMb8cOlVCABQhZuowQQA2JODyJsEANJ5744l
AAChBAAglABAtOb3P27eFyIAAKEEACjBd9HjCQDksrnhBABops4XAHU+SWUCAKG8/iMAAKEEABL1
eP2/cuviODKFAACEEgCIs/3rtm+ADxIAyNJp/d3/rEgAAEIJAATxrs1zAgAp+q2/O/dFCQBEKPvu
78eRTiQAwCUGd10CAPvLef3nLgIAm+s6stVe/6t9nuIEAHbmFZtXvJ/9AYA+/nzX++9w8XVbnKZz
AoAd9V9/NiAAsJ0h61/w9d8XAPcSANjLCutPEQLAHI9ffz5+/Tn7U0A0AWAmDWjv06/ef4frr//u
f4oQACbTgPZ6NsDO7kQAmM91UBSv/3UIAFVoQEt9DgF2djMCQCEa0FLrBjRZf//nr1IEgFpcB7XU
rgGV3/0rf7biBICKNGBLXv+rEQCK0oAmmrwdV7788fp/hQA0Y7COO/isXAc1cXEiLezGBIDqNGCi
Vuvv8qcmAWABGnDRuR2vv/5OJxcJAGtwHXTRvVtpWxMIQEsW6ogrT8kTHqPh+nv9r0wAWIwGnHZw
MZdYf5oQgMbM0+uaPB/XQae9Oe6rvFav8jmLEwBWpQHnvDKdbVfV6399AtCeYXpJ8yfjUbfy+P1p
ofX3+t+KAHRhmP6t0zNxHXTCbwPafE+t/yoEgB1owL3+mlF7mkwAejFJzw14Gh74vZpf+9x4/V+I
AHRkkm6GPQfXQdP54nctAtCXPRr/BDzzWXqvv9f/5gSgu+Q9mvVrT37ms1j/Fb2f/QEi3Pbox7cP
sz/IONMnOPCZT+TmZ1FOAONM38Rh6vxK63ySjQ1Yf6//nQjAUNt/S1nwF1jt82zGu//S3n38Iq1z
bHY7UX9nN3vgB3X9fRmz/l7/+xGAEhbdpvqj/5tFn/MV/X6PrP8GBIAsaQ3oFADrvwffAZCl4LcU
y3Hvvw0BIJEGnDZs/b3+DyAAhNKAe/34/If134wAkMt10HEjr32s/zACQDoNeJNL/10JAGjAi0Ze
+9x4/R9JAODhwXVQDdZ/MAGAv2nARNZ/PAGAf9CA54aNsvWfQgDgd66DnhswzdZ/FgGA/6YBbE8A
4EUacNP1Dd3r/0QCAK9xHXTTaaat/1wCAG/TgB6s/3QCAIdoQNu9tv4VCAAc5Tqo1Wpb/yIEAO6j
AdP/CrQiAHC38AZcYf1LEQA4I/k66NyIP35/sv7VCACcpwGd/vuMIQBwSWwDjrP+ZQkAXJV5HXRw
1q1/ZQIAbWjAif8CcwkANBPYgJf4yncJAgAtpV0H/efKm/5VCAC0l9wA678QAYAuAhvg2mc5AgC9
RF0Hmf4VCQD0ldMAliMA0J0GUJMAwAhR10GsQgBgHA2gFAGAoTSAOgQARnMdRBECAHNoANMJAEyj
AcwlADCT6yAmEgCYTwOYQgCgBA1gPAGAKlwHMZgAQC0awDACAOVoAGMIAFTkOogBBADq0gC6EgAo
TQPoRwCgOtdBdCIAsAYNoDkBgGVoAG0JAKzEdRANCQCsRwNoQgBgSRrAdQIAq3IdxEUCAGvTAE4T
AFieBnCOAMAOXAdxggDAPjSAuwgAbEUDOE4AYDeugzhIAGBPGsCb3n388jT7MwAwgRMAQCgBAAgl
AAChBAAglAAAhBIAgFACABBKAABCCQBAKAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJAEAoAQAI
JQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkAQCgBAAglAAChBAAglAAAhBIAgFACABBKAABCCQBAKAEA
CCUAAKEEACCUAACEEgCAUAIAEEoAAEIJAEAoAQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkAQCgB
AAglAAChBAAglAAAhBIAgFACABBKAABCCQBAKAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJAEAo
AQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkAQCgBAAglAAChBAAglAAAhBIAgFACABBKAABCCQBA
KAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJAEAoAQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkA
QCgBAAglAAChBAAglAAAhBIAgFACABBKAABCCQBAKAEACCUAAKEEACCUAACEEgCAUAIAEEoAAEIJ
AEAoAQAIJQAAoQQAIJQAAIQSAIBQAgAQSgAAQgkAQCgBAAglAAChBAAglAAAhBIAgFACABBKAABC
/R9RErI4lPA8vwAAAABJRU5ErkJggg=="""; pathlib.Path("res/mipmap/icon.png").write_bytes(base64.b64decode(data))'
AJ=""
for f in "$HOME/parking-app/android.jar" "$PREFIX/share/aapt/android.jar" "$D/android.jar"; do
    if [ -f "$f" ]; then AJ="$f"; break; fi
done
if [ -z "$AJ" ]; then
    python3 -c 'import urllib.request; urllib.request.urlretrieve("https://github.com/Reginer/aosp-android-jar/raw/main/android-34/android.jar", "android.jar")'
    AJ="$D/android.jar"
fi

rm -rf gen obj dexout res.zip base.apk aligned.apk assets lib
mkdir gen obj dexout
aapt2 compile --no-crunch --dir res -o res.zip
aapt2 link -o base.apk -I "$AJ" --manifest AndroidManifest.xml res.zip --java gen --min-sdk-version 26 --target-sdk-version 34 --version-code 87 --version-name 2.7
javac -encoding UTF-8 -source 8 -target 8 -cp "$AJ" -d obj $(find src gen -name '*.java')
d8 --release --min-api 26 --lib "$AJ" --output dexout $(find obj -name '*.class')
zip -qj base.apk dexout/classes.dex
if command -v zipalign >/dev/null 2>&1; then zipalign -f 4 base.apk aligned.apk; else cp base.apk aligned.apk; fi
# 署名鍵のパスワードは、環境変数か端末内だけの設定ファイルから読む
if [ -z "$KEY_PASSWORD" ] && [ -f "$HOME/.config/workbenchnote/read-aloud-key-password" ]; then
    KEY_PASSWORD=$(cat "$HOME/.config/workbenchnote/read-aloud-key-password")
fi
if [ -z "$KEY_PASSWORD" ]; then
    printf "署名鍵のパスワード: "
    read -s KEY_PASSWORD
    echo
fi
if [ ! -f key.jks ]; then
    keytool -genkeypair -keystore key.jks -alias k -keyalg RSA -keysize 2048 -validity 10000 -storepass "$KEY_PASSWORD" -keypass "$KEY_PASSWORD" -dname "CN=read-aloud"
fi
apksigner sign --ks key.jks --ks-pass "pass:$KEY_PASSWORD" --key-pass "pass:$KEY_PASSWORD" --out read-aloud.apk aligned.apk
cp read-aloud.apk /sdcard/Download/read-aloud.apk 2>/dev/null || true
echo "BUILD_OK"
aapt2 dump badging read-aloud.apk | head -n 4
ls -l read-aloud.apk
sha256sum read-aloud.apk
echo "完成: Download/read-aloud.apk をファイルアプリでタップしてインストールしてください"
