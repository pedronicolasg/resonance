package br.resonance.resonance

import android.Manifest
import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Ponte nativa da biblioteca. REGRA CRÍTICA: só é consultado o volume primário
 * (external_primary) e somente caminhos relativos "Music/" e "Music/<subpastas>/".
 * Nenhuma outra pasta é lida, listada ou indexada.
 */
class MainActivity : AudioServiceActivity() {
    private val channelName = "br.resonance/library"
    private val permissionRequestCode = 7001
    private val io = Executors.newSingleThreadExecutor()
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickName: String = "cover.jpg"
    private var pendingLyrics: MethodChannel.Result? = null
    private var channel: MethodChannel? = null

    // Ação de atalho com que o app foi aberto (consumida uma vez pelo Dart).
    private var launchAction: String? = null

    private val pickImageRequestCode = 7002
    private val pickLyricsRequestCode = 7003

    // Avisa o Dart quando a mídia do aparelho muda (o Dart refaz a leitura de Music/).
    private val mediaObserver = object : ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) {
            channel?.invokeMethod("libraryChanged", null)
        }
    }

    private fun actionFor(intent: Intent?): String? = when (intent?.action) {
        "br.resonance.action.SHUFFLE" -> "shuffle"
        "br.resonance.action.RESUME" -> "resume"
        syncAction -> "sync"
        else -> null
    }

    // Sincronização por USB: o computador (adb) deixa um pedido na pasta própria do
    // app e avisa com este broadcast. O Dart lê o pedido; o resultado 1 diz ao
    // computador que o app estava aberto e recebeu o aviso.
    private val syncAction = "br.resonance.action.SYNC"
    private val syncReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val ch = channel ?: return
            ch.invokeMethod("launchAction", "sync")
            if (isOrderedBroadcast) resultCode = 1
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        launchAction = actionFor(intent)
        contentResolver.registerContentObserver(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, true, mediaObserver
        )
        ContextCompat.registerReceiver(
            this, syncReceiver, IntentFilter(syncAction), ContextCompat.RECEIVER_EXPORTED
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val action = actionFor(intent)
        if (action != null) channel?.invokeMethod("launchAction", action)
    }

    override fun onStart() {
        super.onStart()
        DownloadService.appVisible = true
    }

    override fun onStop() {
        DownloadService.appVisible = false
        super.onStop()
    }

    override fun onDestroy() {
        contentResolver.unregisterContentObserver(mediaObserver)
        try {
            unregisterReceiver(syncReceiver)
        } catch (e: IllegalArgumentException) {
            // não registrado
        }
        super.onDestroy()
    }

    // Seletor de arquivo de letra (.lrc/.txt). O texto é devolvido ao Dart; nada é copiado.
    private fun launchLyricsPicker() {
        val intent = Intent(Intent.ACTION_GET_CONTENT)
            .setType("*/*")
            .addCategory(Intent.CATEGORY_OPENABLE)
        @Suppress("DEPRECATION")
        startActivityForResult(intent, pickLyricsRequestCode)
    }

    // Seletor de imagens do sistema (sem permissão extra). Somente imagens.
    private fun launchImagePicker() {
        val intent = Intent(Intent.ACTION_GET_CONTENT)
            .setType("image/*")
            .addCategory(Intent.CATEGORY_OPENABLE)
        @Suppress("DEPRECATION")
        startActivityForResult(intent, pickImageRequestCode)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == pickLyricsRequestCode) {
            val lyricsResult = pendingLyrics ?: return
            pendingLyrics = null
            val lyricsUri = if (resultCode == RESULT_OK) data?.data else null
            if (lyricsUri == null) {
                lyricsResult.success(null)
                return
            }
            io.execute {
                try {
                    val bytes = contentResolver.openInputStream(lyricsUri)?.use { it.readBytes() }
                        ?: throw IllegalStateException("Arquivo inválido")
                    if (bytes.size > 512 * 1024) throw IllegalStateException("Arquivo grande demais para uma letra")
                    val text = String(bytes, Charsets.UTF_8)
                    runOnUiThread { lyricsResult.success(text) }
                } catch (e: Exception) {
                    runOnUiThread { lyricsResult.error("LYRICS_ERROR", e.message, null) }
                }
            }
            return
        }
        if (requestCode != pickImageRequestCode) return
        val result = pendingPick ?: return
        pendingPick = null
        val uri = if (resultCode == RESULT_OK) data?.data else null
        if (uri == null) {
            result.success(null)
            return
        }
        val name = pendingPickName
        io.execute {
            try {
                val path = saveCover(uri, name)
                runOnUiThread { result.success(path) }
            } catch (e: Exception) {
                runOnUiThread { result.error("COVER_ERROR", e.message, null) }
            }
        }
    }

    private fun audioPermission(): String =
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
        else Manifest.permission.READ_EXTERNAL_STORAGE

    private fun granted(p: String) =
        ContextCompat.checkSelfPermission(this, p) == PackageManager.PERMISSION_GRANTED

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "br.resonance/downloads")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "show" -> DownloadService.show(
                            applicationContext,
                            call.argument<String>("text") ?: "",
                            call.argument<Int>("percent") ?: -1
                        )
                        "hide" -> DownloadService.hide(applicationContext)
                        "done" -> DownloadService.done(applicationContext, call.argument<String>("text") ?: "")
                        "killChildren" -> DownloadService.killChildren(call.argument<String>("path") ?: "")
                        else -> return@setMethodCallHandler result.notImplemented()
                    }
                    result.success(null)
                } catch (e: Exception) {
                    result.error("DOWNLOAD_SERVICE", e.message, null)
                }
            }
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> result.success(granted(audioPermission()))
                    "requestPermission" -> requestPermission(result)
                    "queryMusic" -> runAsync(result) { queryMusic() }
                    "scanFiles" -> {
                        val paths = call.argument<List<String>>("paths") ?: emptyList()
                        runAsync(result) { scanFiles(paths) }
                    }
                    "artwork" -> {
                        val id = (call.argument<Number>("id"))?.toLong()
                        if (id == null) result.success(null)
                        else runAsync(result) { artwork(id) }
                    }
                    "pickCover" -> {
                        if (pendingPick != null) {
                            result.success(null)
                        } else {
                            pendingPick = result
                            pendingPickName = File(call.argument<String>("name") ?: "cover.jpg").name
                            launchImagePicker()
                        }
                    }
                    "pickLyrics" -> {
                        if (pendingLyrics != null) {
                            result.success(null)
                        } else {
                            pendingLyrics = result
                            launchLyricsPicker()
                        }
                    }
                    "takeLaunchAction" -> {
                        val action = launchAction
                        launchAction = null
                        result.success(action)
                    }
                    "updateWidget" -> {
                        getSharedPreferences("widget", MODE_PRIVATE).edit()
                            .putString("title", call.argument<String>("title") ?: "")
                            .putString("artist", call.argument<String>("artist") ?: "")
                            .putBoolean("playing", call.argument<Boolean>("playing") ?: false)
                            .apply()
                        PlayerWidget.refresh(this)
                        result.success(null)
                    }
                    "manufacturer" -> result.success(Build.MANUFACTURER)
                    "openAppSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                .setData(Uri.fromParts("package", packageName, null))
                        )
                        result.success(null)
                    }
                    "openBatterySettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        } catch (e: Exception) {
                            startActivity(
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                    .setData(Uri.fromParts("package", packageName, null))
                            )
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun <T> runAsync(result: MethodChannel.Result, block: () -> T) {
        io.execute {
            try {
                val value = block()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("LIBRARY_ERROR", e.message, null) }
            }
        }
    }

    private fun requestPermission(result: MethodChannel.Result) {
        val missing = ArrayList<String>()
        if (!granted(audioPermission())) missing.add(audioPermission())
        if (Build.VERSION.SDK_INT >= 33 && !granted(Manifest.permission.POST_NOTIFICATIONS)) {
            missing.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.success(granted(audioPermission()))
            return
        }
        pendingPermission = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), permissionRequestCode)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permissionRequestCode) {
            pendingPermission?.success(granted(audioPermission()))
            pendingPermission = null
        }
    }

    private fun escapeLike(s: String) =
        s.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")

    /** Consulta o MediaStore restrita ao volume primário e a Music/. */
    private fun queryMusic(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        val modern = Build.VERSION.SDK_INT >= 29
        val collection: Uri =
            if (modern) MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            else MediaStore.Audio.Media.EXTERNAL_CONTENT_URI

        val projection = ArrayList<String>().apply {
            add(MediaStore.Audio.Media._ID)
            add(MediaStore.Audio.Media.DISPLAY_NAME)
            add(MediaStore.Audio.Media.TITLE)
            add(MediaStore.Audio.Media.ARTIST)
            add(MediaStore.Audio.Media.ALBUM)
            add(MediaStore.Audio.Media.ALBUM_ID)
            add(MediaStore.Audio.Media.DURATION)
            add(MediaStore.Audio.Media.TRACK)
            add(MediaStore.Audio.Media.YEAR)
            add(MediaStore.Audio.Media.MIME_TYPE)
            add(MediaStore.Audio.Media.SIZE)
            add(MediaStore.Audio.Media.DATE_ADDED)
            if (modern) {
                add(MediaStore.Audio.Media.RELATIVE_PATH)
                add(MediaStore.Audio.Media.VOLUME_NAME)
            } else {
                @Suppress("DEPRECATION")
                add(MediaStore.Audio.Media.DATA)
            }
        }.toTypedArray()

        val musicDir = File(Environment.getExternalStorageDirectory(), "Music").absolutePath + "/"
        val selection: String
        val args: Array<String>
        if (modern) {
            selection = "${MediaStore.Audio.Media.RELATIVE_PATH} LIKE ? ESCAPE '\\' " +
                "AND ${MediaStore.Audio.Media.IS_PENDING} = 0"
            args = arrayOf("Music/%")
        } else {
            @Suppress("DEPRECATION")
            selection = "${MediaStore.Audio.Media.DATA} LIKE ? ESCAPE '\\'"
            args = arrayOf(escapeLike(musicDir) + "%")
        }

        contentResolver.query(
            collection, projection, selection, args,
            "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"
        )?.use { c ->
            val iId = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val iName = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val iTitle = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val iArtist = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val iAlbum = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val iAlbumId = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val iDur = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val iTrack = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
            val iYear = c.getColumnIndexOrThrow(MediaStore.Audio.Media.YEAR)
            val iMime = c.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
            val iSize = c.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            val iAdded = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)
            val iRel = if (modern) c.getColumnIndexOrThrow(MediaStore.Audio.Media.RELATIVE_PATH) else -1
            val iVol = if (modern) c.getColumnIndexOrThrow(MediaStore.Audio.Media.VOLUME_NAME) else -1
            @Suppress("DEPRECATION")
            val iData = if (modern) -1 else c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)

            while (c.moveToNext()) {
                val id = c.getLong(iId)
                val relative: String
                val volume: String
                if (modern) {
                    relative = c.getString(iRel) ?: continue
                    volume = c.getString(iVol) ?: continue
                } else {
                    val data = c.getString(iData) ?: continue
                    if (!data.startsWith(musicDir)) continue
                    val parent = File(data).parentFile?.absolutePath ?: continue
                    val rest = parent.removePrefix(File(Environment.getExternalStorageDirectory(), "").absolutePath).trimStart('/')
                    relative = "$rest/"
                    volume = "external_primary"
                }
                out.add(
                    mapOf(
                        "id" to id,
                        "uri" to ContentUris.withAppendedId(collection, id).toString(),
                        "displayName" to c.getString(iName),
                        "title" to c.getString(iTitle),
                        "artist" to c.getString(iArtist),
                        "album" to c.getString(iAlbum),
                        "albumId" to c.getLong(iAlbumId),
                        "durationMs" to c.getLong(iDur),
                        "track" to c.getInt(iTrack),
                        "year" to c.getInt(iYear),
                        "mimeType" to c.getString(iMime),
                        "size" to c.getLong(iSize),
                        "dateAdded" to c.getLong(iAdded),
                        "relativePath" to relative,
                        "volume" to volume
                    )
                )
            }
        }
        return out
    }

    /**
     * Pede ao sistema que indexe já os arquivos que o computador acabou de enviar.
     * Só aceita caminhos dentro de Music/ (a mesma regra da leitura da biblioteca).
     */
    private fun scanFiles(relativePaths: List<String>): Int {
        val root = Environment.getExternalStorageDirectory()
        val files = relativePaths.filter { rel ->
            val parts = rel.split('/').filter { it.isNotEmpty() }
            parts.size >= 2 && parts.first() == "Music" && parts.none { it == ".." || it == "." }
        }.map { File(root, it).absolutePath }
        if (files.isEmpty()) return 0
        val latch = CountDownLatch(files.size)
        MediaScannerConnection.scanFile(applicationContext, files.toTypedArray(), null) { _, _ ->
            latch.countDown()
        }
        latch.await(60, TimeUnit.SECONDS)
        return files.size
    }

    /** Copia a imagem escolhida (redimensionada, JPEG) para filesDir/covers. */
    private fun saveCover(uri: Uri, name: String): String {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        var sample = 1
        while (bounds.outWidth / sample > 1600 || bounds.outHeight / sample > 1600) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        val bitmap = contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
            ?: throw IllegalStateException("Imagem inválida")
        val dir = File(filesDir, "covers").apply { mkdirs() }
        val file = File(dir, name)
        FileOutputStream(file).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
        return file.absolutePath
    }

    /** Extrai a capa embutida/associada para o cache privado do app (não copia o áudio). */
    private fun artwork(id: Long): String? {
        val dir = File(cacheDir, "art").apply { mkdirs() }
        val file = File(dir, "$id.jpg")
        if (file.exists() && file.length() > 0) return file.absolutePath
        val uri = ContentUris.withAppendedId(MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), id)
        val bitmap = try {
            if (Build.VERSION.SDK_INT >= 29) contentResolver.loadThumbnail(uri, Size(600, 600), null)
            else null
        } catch (e: Exception) {
            null
        } ?: return null
        FileOutputStream(file).use { bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 90, it) }
        return file.absolutePath
    }
}
