package funkin.utils;

#if ((mac || macos) && legacy_mac_ci)
import flixel.FlxG;
import funkin.Mods;
import funkin.data.ClientPrefs;
import funkin.states.PlayState;
import funkin.states.StoryMenuState;
import funkin.video.FunkinVideoSprite;
import lime.ui.KeyCode;
import haxe.io.Path;
import sys.io.File;

/** Opt-in test of the actual packaged binary. Never run, inject input or write a frame during a normal launch. */
class MacSmoke
{
	static var state:String = "";
	static var since:Float;
	static var lastPulse:Float = 0;
	static var held:Null<KeyCode>;
	static var released:Float;
	static var start:Float;
	static var stageNames:Map<String,Bool> = [];
	static var sawIntro:Bool = false;
	static var audioStart:Float = -1;
	static var inputs:Int = 0;
	static var initialHits = -1;
	static var initialScore = 0;
	static var notePulse = false;
	static var noteConfirmed = false;
	static var storyMovie = false;
	static var dialogueInput = false;
	static var lastStatus:Float = -1000;
	static var lastFrame:Float = 0;
	static var restore:Bool = false;
	static var done:Bool = false;

	public static function install():Void
	{
		restore = Sys.args().indexOf("--legacy-ci-restore") >= 0;
		if (!restore && Sys.args().indexOf("--legacy-ci-smoke") < 0) return;
		start = since = haxe.Timer.stamp();
		FlxG.signals.postUpdate.add(step);
	}

	static function tap(code:KeyCode, now:Float):Void
	{
		if (held != null || now-lastPulse < 1.0) return;
		held = code;
		released = now+.12;
		lastPulse = now;
		inputs++;
		FlxG.stage.window.onKeyDown.dispatch(code, cast 0);
	}

	static function capture():Bool
	{
		var frame = FlxG.stage.window.readPixels();
		if (frame == null || frame.width < 100 || frame.height < 100 || frame.data == null) return false;
		var bins:Map<Int,Bool> = [];
		var colors = 0;
		for (y in 0...34) for (x in 0...55)
		{
			var c = frame.getPixel32(Std.int(x * frame.width / 55), Std.int(y * frame.height / 34));
			var rgb = (c >>> 8) & 0xFFFFFF;
			if (!bins.exists(rgb)) { bins.set(rgb, true); colors++; }
		}
		if (colors < 32) return false;
		var png = frame.encode(lime.graphics.ImageFileFormat.PNG);
		if (png == null) return false;
		var path = Path.join([MacFiles.data(),"macOS-smoke-gameplay.png"]);
		File.saveBytes(path, png);
		Sys.println('LEGACY_QA_FRAME=$path');
		Sys.println('LEGACY_QA_RENDER ${frame.width}x${frame.height} sampled colors=$colors');
		return true;
	}

	static function step():Void
	{
		if (done || FlxG.state == null) return;
		var now = haxe.Timer.stamp();
		if (now-start > 200) { Sys.println('LEGACY_QA_TIMEOUT in $state'); Sys.exit(73); }
		if (held != null && now >= released)
		{
			FlxG.stage.window.onKeyUp.dispatch(held, cast 0);
			held = null;
		}
		var name = Type.getClassName(Type.getClass(FlxG.state)).split(".").pop();
		if (name != state)
		{
			state = name; since = now; stageNames.set(name, true); Sys.println('LEGACY_QA_STATE $state');
		}
		if (restore)
		{
			if ((name == "Splash" || name == "TitleState") && now-since > .2)
			{
				if (FlxG.save.data.photosensitive != true || !ClientPrefs.photosensitive
					|| !Mods.enabled.contains("securitydlc") || !sys.FileSystem.exists(MacFiles.listFile()))
				{
					Sys.println("LEGACY_QA_RESTORE_FAILED"); Sys.exit(74);
				}
				Sys.println("LEGACY_QA_RESTORE_OK");
				done = true; FlxG.stage.window.close();
			}
			return;
		}
		switch (name)
		{
			case "Splash":
				for (video in FunkinVideoSprite.instances)
				{
					if (!sawIntro && video.bitmap != null && video.bitmap.bitmapData != null
						&& video.bitmap.bitmapData.width > 64 && video.bitmap.bitmapData.height > 64
						&& video.playing && video.time > .12)
					{
						sawIntro = true;
						Sys.println('LEGACY_QA_VIDEO ${video.bitmap.bitmapData.width}x${video.bitmap.bitmapData.height}');
					}
				}
				if (sawIntro && now-since > 2) tap(KeyCode.RETURN, now);
			case "FlashingState":
				if (now-since > .55) tap(KeyCode.ESCAPE, now);
			case "TitleState", "MainMenuState":
				if (now-since > .9) tap(KeyCode.RETURN, now);
			case "StoryMenuState":
				if (now-since > .8) tap(StoryMenuState.currentNode == "root" ? KeyCode.RIGHT : KeyCode.RETURN, now);
			case "PlayState":
				var p:PlayState = cast FlxG.state;
				var countdown:Bool = @:privateAccess p.startedCountdown;
				if (now-lastStatus > 12)
				{
					lastStatus = now;
					var inst = p.audio == null ? null : p.audio.inst;
					Sys.println('LEGACY_QA_PLAY_STATE song=${PlayState.SONG.song} cutscene=${p.inCutscene} countdown=$countdown '
						+ 'audio=${inst != null && inst.playing} ms=${inst == null ? -1 : inst.time} hits=${p.songHits} score=${p.songScore}');
				}
				if (!countdown && now-since > 2.5)
				{
					// Week 1's actual song script plays a movie, then waits for ACCEPT on 15 lines.
					// Use the original game inputs: BACK skips a playing movie, SPACE reads the dialogue.
					var moviePlaying = false;
					for (v in FunkinVideoSprite.instances)
						if (v != null && v.exists && v.playing && v.time > .2) { moviePlaying = true; break; }
					if (moviePlaying)
					{
						if (!storyMovie) { storyMovie=true; Sys.println("LEGACY_QA_STORY_MOVIE"); }
						tap(KeyCode.ESCAPE, now);
					}
					else if (p.inCutscene)
					{
						if (!dialogueInput) { dialogueInput=true; Sys.println("LEGACY_QA_STORY_DIALOGUE"); }
						tap(KeyCode.SPACE, now);
					}
				}
				if (p.audio != null && p.audio.inst != null && p.audio.inst.playing && p.audio.inst.time > 0)
				{
					var t = p.audio.inst.time;
					if (audioStart < 0) audioStart = t;
					if (t-audioStart < 1300) return;
					if (!sawIntro || !stageNames.exists("FlashingState") || !stageNames.exists("TitleState")
						|| !stageNames.exists("MainMenuState") || !stageNames.exists("StoryMenuState")
						|| !PlayState.isStoryMode || !Mods.enabled.contains("securitydlc")
						|| p.dad == null || p.boyfriend == null || p.strumLineNotes.length < 4
						|| !StringTools.startsWith(PlayState.SONG.song.toLowerCase(), "sussus moogus")) return;
					// No game-state writes: exercise an ordinary bound arrow key on an actual
					// hittable chart note and require the game's own score/hit counters to change.
					if (p.cpuControlled || p.practiceMode || p.playFields == null) return;
					if (initialHits < 0) { initialHits = p.songHits; initialScore = p.songScore; }
					if (!notePulse || p.songHits <= initialHits || p.songScore <= initialScore)
					{
						if (held != null || now-lastPulse < 1.0) return;
						var keys = [KeyCode.LEFT, KeyCode.DOWN, KeyCode.UP, KeyCode.RIGHT];
						for (field in p.playFields.members)
							if (field != null && field.canInput())
								for (dir in 0...4) for (note in field.getTapNotes(dir))
									if (!note.ignoreNote && !note.hitCausesMiss && !note.blockHit && !note.ratingDisabled
										&& Math.abs(p.getSongTime()-note.strumTime) < 70)
									{
										notePulse = true; tap(keys[dir], now); return;
									}
						return;
					}
					if (!noteConfirmed)
					{
						noteConfirmed = true;
						Sys.println('LEGACY_QA_NOTE_HIT hits=${p.songHits} score=${p.songScore} botplay=${p.cpuControlled}');
					}
					if (now-lastFrame < 1.5) return;
					lastFrame = now;
					if (!capture()) return;
					Sys.println('LEGACY_QA_PLAY_OK song=${PlayState.SONG.song} audio_ms=${t-audioStart} strums=${p.strumLineNotes.length} input_pulses=$inputs');
					done = true;
					FlxG.stage.window.close();
				}
			default:
		}
	}
}
#end
