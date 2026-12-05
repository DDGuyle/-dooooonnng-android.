package com.dooooong.boxing;
import android.app.Activity;
import android.os.*;
import android.content.Context;
import android.hardware.*;
import android.webkit.*;
import android.view.View;
import java.util.Locale;
public class MainActivity extends Activity implements SensorEventListener {
 WebView web; SensorManager sensors; Sensor accel; boolean enabled, calibrated; float bx,by,fx,fy; long last;
 @Override public void onCreate(Bundle savedInstanceState){super.onCreate(savedInstanceState);getWindow().getDecorView().setSystemUiVisibility(5894);web=new WebView(this);web.setBackgroundColor(0xff111111);web.getSettings().setJavaScriptEnabled(true);web.getSettings().setDomStorageEnabled(true);web.getSettings().setAllowFileAccess(true);web.setWebChromeClient(new WebChromeClient());web.addJavascriptInterface(new Bridge(),"AndroidBridge");setContentView(web);web.setOnLongClickListener(v->true);web.setLongClickable(false);web.setHapticFeedbackEnabled(false);web.setOnTouchListener((v,event)->{v.getParent().requestDisallowInterceptTouchEvent(true);return false;});if(Build.VERSION.SDK_INT>=29){web.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,orr,ob)->{int w=v.getWidth(),h=v.getHeight();if(w>0&&h>0){int edge=(int)(24*getResources().getDisplayMetrics().density);v.setSystemGestureExclusionRects(java.util.Arrays.asList(new android.graphics.Rect(0,0,edge,h),new android.graphics.Rect(Math.max(0,w-edge),0,w,h)));}});}sensors=(SensorManager)getSystemService(Context.SENSOR_SERVICE);accel=sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);web.loadUrl("file:///android_asset/index.html");}
 public class Bridge { @JavascriptInterface public void vibrate(int ms){Vibrator v=(Vibrator)getSystemService(Context.VIBRATOR_SERVICE);if(v!=null&&v.hasVibrator()){int n=Math.max(1,Math.min(500,ms));if(Build.VERSION.SDK_INT>=26)v.vibrate(VibrationEffect.createOneShot(n,VibrationEffect.DEFAULT_AMPLITUDE));else v.vibrate(n);}} @JavascriptInterface public void startMotion(){runOnUiThread(()->{enabled=true;calibrated=false;register();});}}
 void register(){if(enabled&&accel!=null)sensors.registerListener(this,accel,SensorManager.SENSOR_DELAY_GAME);}
 @Override public void onWindowFocusChanged(boolean focus){super.onWindowFocusChanged(focus);if(focus)getWindow().getDecorView().setSystemUiVisibility(5894);}
 @Override protected void onResume(){super.onResume();if(web!=null)web.onResume();register();}
 @Override protected void onPause(){if(sensors!=null)sensors.unregisterListener(this);if(web!=null)web.onPause();super.onPause();}
 public void onSensorChanged(SensorEvent e){float ax=e.values[0],ay=e.values[1],az=e.values[2];int rot=getWindowManager().getDefaultDisplay().getRotation();float lateral=rot==1?-ay:rot==3?ay:rot==2?-ax:ax;float vertical=rot==1?ax:rot==3?-ax:rot==2?-ay:ay;float x=(float)Math.atan2(lateral,Math.sqrt(vertical*vertical+az*az));float y=(float)Math.atan2(az,vertical);if(!calibrated){bx=x;by=y;fx=fy=0;calibrated=true;}float delta=y-by;while(delta>Math.PI)delta-=2*Math.PI;while(delta< -Math.PI)delta+=2*Math.PI;fx+=.18f*((x-bx)/.45f-fx);fy+=.18f*(delta/.38f-fy);long n=SystemClock.elapsedRealtime();if(n-last<50)return;last=n;web.evaluateJavascript(String.format(Locale.US,"if(window.nativeMotion)window.nativeMotion(%.3f,%.3f)",Math.max(-1,Math.min(1,fx)),Math.max(-2,Math.min(2,fy))),null);}
 public void onAccuracyChanged(Sensor s,int a){}
 @Override public void onBackPressed(){web.evaluateJavascript("document.querySelector('#pause').click()",null);}
}