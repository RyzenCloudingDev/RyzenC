package com.xstreaming;

import android.app.Activity;
import android.os.Bundle;
import android.view.View;
import android.view.WindowManager;

import org.mozilla.geckoview.GeckoRuntime;
import org.mozilla.geckoview.GeckoRuntimeSettings;
import org.mozilla.geckoview.GeckoSession;
import org.mozilla.geckoview.GeckoSessionSettings;
import org.mozilla.geckoview.GeckoView;

/**
 * Tela de navegador com o motor do Firefox (GeckoView) para sites que precisam de recursos que o WebView
 * do Android não tem (ex.: FivePlay exige memória isolada, crossOriginIsolated). Abre em modo desktop.
 * Extras da intent: "url" (String) e "desktop" (boolean, padrão true).
 */
public class RyzenGeckoActivity extends Activity {
    private static GeckoRuntime sRuntime; // um só por processo
    private GeckoView view;
    private GeckoSession session;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        immersive();

        String url = getIntent().getStringExtra("url");
        boolean desktop = getIntent().getBooleanExtra("desktop", true);
        if (url == null || url.isEmpty()) { finish(); return; }

        view = new GeckoView(this);
        setContentView(view);

        if (sRuntime == null) {
            sRuntime = GeckoRuntime.create(getApplicationContext(), new GeckoRuntimeSettings.Builder().build());
        }

        GeckoSessionSettings.Builder sb = new GeckoSessionSettings.Builder().usePrivateMode(false);
        if (desktop) {
            sb.userAgentMode(GeckoSessionSettings.USER_AGENT_MODE_DESKTOP);
            sb.viewportMode(GeckoSessionSettings.VIEWPORT_MODE_DESKTOP);
        }
        session = new GeckoSession(sb.build());
        session.setContentDelegate(new GeckoSession.ContentDelegate() {
            @Override
            public void onFullScreen(GeckoSession s, boolean fullScreen) {
                immersive(); // a tela já é imersiva; mantém assim ao entrar/sair do fullscreen da página
            }

            @Override
            public void onCrash(GeckoSession s) {
                finish();
            }
        });
        session.open(sRuntime);
        view.setSession(session);
        session.loadUri(url);
    }

    @SuppressWarnings("deprecation")
    private void immersive() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) immersive();
    }

    @Override
    public void onBackPressed() {
        finish(); // voltar fecha o jogo e volta ao app
    }

    @Override
    protected void onDestroy() {
        try {
            if (view != null) view.releaseSession();
            if (session != null) session.close();
        } catch (Throwable t) { /* ignore */ }
        super.onDestroy();
    }
}
