package funkin.utils;

#if ((mac || macos) && !ASSET_REDIRECT)
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import lime.system.System;
import funkin.FunkinAssets;

/** Original assets stay in the signed bundle. Writable data belongs to the player. */
class MacFiles
{
	static var storage:Null<String>;
	static var ready = false;
	public static function prepare():Void
	{
		var executable = FileSystem.fullPath(Sys.programPath());
		var contents = Path.directory(Path.directory(executable));
		var resources = Path.join([contents, "Resources"]);
		if (!FileSystem.exists(Path.join([resources, "assets"])))
			throw 'Game assets are missing from $resources. Move the entire .app, not its executable.';
		Sys.setCwd(resources);
		// Package the two optional BD-J data jars as resources, never unsigned executables.
		// libbluray accepts its jar directory through LIBBLURAY_CP with a trailing slash.
		var bdj = Path.join([resources, "VLC", "bdj"]);
		if (Sys.getEnv("LIBBLURAY_CP") == null && FileSystem.exists(bdj)) Sys.putEnv("LIBBLURAY_CP", bdj + "/");
		ready = true;
		FileSystem.createDirectory(userContent());
	}

	public static function data():String
	{
		if (storage == null)
		{
			var appData = System.applicationStorageDirectory;
			if (appData == null || appData.length == 0) throw 'No Application Support directory is available.';
			storage = Path.normalize(appData);
			FileSystem.createDirectory(storage);
		}
		return storage;
	}

	public static inline function userContent():String return Path.join([data(), "content"]);
	public static inline function listFile():String return Path.join([data(), "modsList.txt"]);
	public static function roots():Array<String> return [userContent(), "content"];

	public static function modPath(key:String):String
	{
		// Haxe static field initializers (notably Paths.DEFAULT_FONT) can run before
		// Lime has installed application metadata. Do not poison its cached storage directory.
		if (!ready) return Path.join(["content", key]);
		if (key == "") return userContent();
		// Treat each installed mod as a package: a user copy overrides its bundled version.
		var first = key.split("/")[0];
		var root = FileSystem.exists(Path.join([userContent(), first])) ? userContent() : "content";
		return Path.join([root, key]);
	}

	public static function folder(path:String):String
	{
		if (path == "content" || path == "content/") return userContent();
		if (StringTools.startsWith(path, "content/")) return modPath(path.substr(8));
		return FileSystem.fullPath(path);
	}

	public static function fileVideo(path:String, key:String):Null<String>
	{
		if (path == null || !FunkinAssets.exists(path)) return null;
		if (FileSystem.exists(path)) return FileSystem.fullPath(path);
		// Upstream also permits embedded-only videos. Only that case needs a writable copy.
		var temp = Sys.getEnv("TMPDIR");
		if (temp == null || temp.length == 0) temp = data();
		var dir = Path.join([temp, "com.motorfrog.impostor.video"]);
		FileSystem.createDirectory(dir);
		var dest = Path.join([dir, "fnaf_" + ~/[^a-zA-Z0-9._-]/g.replace(key, "_") + ".mp4"]);
		File.saveBytes(dest, FunkinAssets.getBytes(path));
		return dest;
	}
}
#end
