# youtubedl-android: chamado por JNI/reflexão (Jackson na atualização do yt-dlp,
# commons-compress ao descompactar Python e FFmpeg). O R8 não pode renomear nem remover.
-keep class com.yausername.** { *; }
-keep class org.apache.commons.compress.archivers.zip.** { *; }
