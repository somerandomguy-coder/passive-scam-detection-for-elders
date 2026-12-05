package au.pausentry.pausentry

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * User-started inputs, all on the device:
 *  - readScreenshot: the user PICKS one image (system photo picker, no
 *    storage permission); ML Kit's bundled model reads its text on the
 *    phone. The image is not copied or kept; the text goes only to the app.
 *  - speech: the user describes a call IN THEIR OWN WORDS. On-device speech
 *    recognition only. This never touches call audio (AGENTS.md rule 8):
 *    it uses the microphone while the user taps "Talk", nothing else.
 *  - full-screen warnings: whether Android lets us show the STOP screen
 *    as a full-screen alert, and a shortcut to the setting.
 * Nothing here stores, logs or sends text.
 */
class InputTools(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, CHANNEL)
    private var pendingPick: MethodChannel.Result? = null
    private var pendingMic: MethodChannel.Result? = null
    private var recognizer: SpeechRecognizer? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "readScreenshot" -> pickImage(result)
                "speechAvailable" -> result.success(speechAvailable())
                "startListening" -> startListening(result)
                "stopListening" -> {
                    recognizer?.stopListening()
                    result.success(null)
                }
                "cancelListening" -> {
                    release()
                    result.success(null)
                }
                "canFullScreen" -> result.success(canFullScreen(activity))
                "openFullScreenSettings" -> {
                    openFullScreenSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // ---------- Screenshot OCR ----------

    private fun pickImage(result: MethodChannel.Result) {
        pendingPick?.success(null)
        pendingPick = result
        val i = if (Build.VERSION.SDK_INT >= 33) {
            Intent(MediaStore.ACTION_PICK_IMAGES)
        } else {
            Intent(Intent.ACTION_GET_CONTENT).setType("image/*")
                .addCategory(Intent.CATEGORY_OPENABLE)
        }
        try {
            activity.startActivityForResult(i, REQ_PICK)
        } catch (_: Exception) {
            pendingPick = null
            result.error("no_picker", "No photo picker on this phone", null)
        }
    }

    /** Returns true if it handled the result. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_PICK) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            result.success(null) // user cancelled
            return true
        }
        val image = try {
            InputImage.fromFilePath(activity, uri)
        } catch (_: Exception) {
            result.error("bad_image", "Could not open that picture", null)
            return true
        }
        val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        reader.process(image)
            .addOnSuccessListener { text ->
                result.success(text.text.trim())
                reader.close()
            }
            .addOnFailureListener {
                result.error("ocr_failed", "Could not read text in that picture", null)
                reader.close()
            }
        return true
    }

    // ---------- Speech (the user's own words) ----------

    // DECISION: on-device recognition only (docs/03: the cloud recogniser
    // would send the user's words off the phone). If the phone has no
    // on-device recogniser, the app asks the user to type instead.
    private fun speechAvailable(): Boolean =
        Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)

    private fun startListening(result: MethodChannel.Result) {
        if (!speechAvailable()) {
            result.error("no_speech", "No on-device speech recognition", null)
            return
        }
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED) {
            pendingMic = result
            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQ_MIC)
            return
        }
        begin(result)
    }

    /** Returns true if it handled the result. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQ_MIC) return false
        val result = pendingMic ?: return true
        pendingMic = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) begin(result)
        else result.error("no_mic", "Microphone not allowed", null)
        return true
    }

    private fun begin(result: MethodChannel.Result) {
        release()
        val r = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        recognizer = r
        r.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) = send("speechState", "listening")
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() = send("speechState", "thinking")
            override fun onEvent(eventType: Int, params: Bundle?) {}
            override fun onPartialResults(partial: Bundle?) =
                send("speechPartial", best(partial))
            override fun onResults(results: Bundle?) {
                send("speechFinal", best(results))
                release()
            }
            override fun onError(error: Int) {
                send("speechError", when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH,
                    SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "no_words"
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "no_mic"
                    else -> "failed"
                })
                release()
            }
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            // Older people may pause to think: allow longer silences.
            .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L)
            .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L)
        r.startListening(intent)
        result.success(null)
    }

    private fun best(b: Bundle?): String =
        b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""

    private fun send(method: String, arg: String) =
        activity.runOnUiThread { channel.invokeMethod(method, arg) }

    fun release() {
        recognizer?.destroy()
        recognizer = null
    }

    // ---------- Full-screen warnings ----------

    private fun openFullScreenSettings() {
        val i = if (Build.VERSION.SDK_INT >= 34) {
            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                Uri.parse("package:${activity.packageName}"))
        } else {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
        }
        try {
            activity.startActivity(i)
        } catch (_: Exception) {
            activity.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName))
        }
    }

    companion object {
        const val CHANNEL = "au.pausentry/inputs"
        private const val REQ_PICK = 4301
        private const val REQ_MIC = 4302

        fun canFullScreen(ctx: Context): Boolean =
            Build.VERSION.SDK_INT < 34 ||
                (ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                    .canUseFullScreenIntent()
    }
}
