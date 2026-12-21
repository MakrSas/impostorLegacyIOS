package funkin.video;

// sigh rework coming again soon
#if VIDEOS_ALLOWED
import hxvlc.flixel.FlxVideoSprite;
import #if (hxvlc > "2.2.6") hxvlc.openfl.Location #else hxvlc.util.Location #end;

import funkin.objects.FunkinCaption;

// with hxvlcs improvements this is less needed but still has its values

/**
 * Handles video playback as a `FlxSprite`. Has additional features for ease
 * 
 * If used in `PlayState`, will autopause when the game is paused too
 * 
 * General Usage:
 * ```haxe
 * 	var video = new FunkinVideoSprite(x,y);
 * 	add(video);
 * 	video.onFormat(()->{
 * 		video.setGraphicSize(0,FlxG.height);
 * 		video.updateHitbox();
 * 		video.screenCenter(FlxAxes.X);
 * 
 * 	});
 * 	if (video.load(Paths.video('pathToVideo')))
 * 	{
 *		video.delayAndStart();
 * 	}
 * ```
 */
@:access(hxvlc.openfl.Video)
class FunkinVideoSprite extends FlxVideoSprite
{
	/**
	 * All currently active video instances
	 */
	public static final instances:Array<FunkinVideoSprite> = [];
	
	/**
	 * Video loading argument to make the video loop
	 * 
	 * Usage:
	 * ```haxe
	 * video.load(Paths.video(''),[FunkinVideoSprite.looping]);
	 * ```
	 */
	public static final looping:String = ':input-repeat=65535';
	
	/**
	 * Video loading argument to make the video muted
	 * Use if your video doesnt require audio
	 * 
	 * Usage:
	 * ```haxe
	 * video.load(Paths.video(''),[FunkinVideoSprite.muted]);
	 * ```
	 */
	public static final muted:String = ':no-audio';
	
	/**
	 * Manually initiates the Libvlc instance
	 */
	public static function init()
	{
		#if (mac || macos)
		// hxvlc appends these options after its default reset-plugins-cache switch.
		// Discover the bundled codecs in memory, never create plugins.dat inside the signed .app.
		hxvlc.util.Handle.init(["--no-reset-plugins-cache", "--no-plugins-cache", "--plugins-scan"]);
		#else
		hxvlc.util.Handle.init();
		#end
	}
	
	/**
	 * Bool that decides if `this` should be affected by states
	 * 
	 * Disable this if you dont want your video to pause when paused in `PlayState`
	 */
	public var tiedToGame:Bool = true;
	
	public var captions:FunkinCaptionGroup;
	
	/**
	 * Creates a new FunkinVideoSprite
	 * @param x `x` position
	 * @param y `y` position
	 * @param oneTimeUse if `true` on video complete, the video will self destroy
	 */
	public function new(x:Float = 0, y:Float = 0, oneTimeUse:Bool = true)
	{
		super(x, y);
		
		instances.push(this);
		
		captions = new FunkinCaptionGroup();
		
		if (oneTimeUse) bitmap.onEndReached.add(this.destroy, true, -10);
	}
	
	/**
	 * Starts the video but sets a delay before starting
	 * 
	 * Recommended over `this.play`
	 * @param delay The delay before the video starts. default is next update call
	 */
	public function delayAndStart(delay:Float = 0)
	{
		FlxTimer.wait(delay, play);
	}
	
	/**
	 * Adds a event to be dispatched when the video reaches its end
	 * @param func the event to be called
	 * @param once if this event should be dispatched once, or every time the video ends.
	 */
	public function onEnd(func:Void->Void, once:Bool = false, priority:Int = 0)
	{
		bitmap.onEndReached.add(func, once, priority);
	}
	
	/**
	 * Adds a event to be dispatched when the video starts
	 * @param func the event to be called
	 * @param once if this event should be dispatched once, or every time the video ends.
	 */
	public function onStart(func:Void->Void, once:Bool = false, priority:Int = 0)
	{
		bitmap.onOpening.add(func, once, priority);
	}
	
	/**
	 * Adds a event to be dispatched when the video has formatted itself 
	 * 
	 * Recommended to setup ur video during this event
	 * example: 
	 * ```haxe
	 * 	onFormat(()->{
	 * 		this.scale.set(3,3);
	 * 		this.updateHitbox();
	 * 		this.cameras = [camera];
	 * 	});
	 * ```
	 * @param func the event to be called
	 * @param once if this event should be dispatched once, or every time the video ends.
	 */
	public function onFormat(func:Void->Void, once:Bool = false, priority:Int = 0)
	{
		bitmap.onFormatSetup.add(func, once, priority);
	}
	
	var _time:Float = -1;
	var _lastTime:Float = -1;
	public var time(get, set):Float;
	public var length(get, never):Float;
	public var playing(get, never):Bool;
	public var percent(get, never):Float;
	
	public override function update(elapsed:Float):Void // flxsound reference
	{
		super.update(elapsed);
		
		if (playing) _time += elapsed;
		
		final secs:Float = (int64ToFloat(bitmap.time) / 1000);
		
		if (Math.abs(secs - _lastTime) > 1 / 60) _time = secs;
		
		_lastTime = secs;
		
		if (ClientPrefs.subtitles)
		{
			captions.time = time;
			
			captions.update(elapsed);
		}
	}
	
	public override function draw():Void
	{
		super.draw();
		
		if (ClientPrefs.subtitles)
		{
			captions.cameras = cameras;
			captions.draw();
		}
	}
	
	inline function get_time():Float return _time;
	inline function set_time(secs:Float):Float
	{
		if (bitmap.mediaPlayer == null) return secs;
		
		bitmap.time = haxe.Int64.fromFloat(secs * 1000);
		return secs;
	}
	
	inline function get_length():Float return (bitmap.length > -1 ? (int64ToFloat(bitmap.length) / 1000) : -1);
	inline function get_playing():Bool return bitmap.isPlaying;
	inline function get_percent():Float return bitmap.position;
	
	inline function int64ToFloat(int:haxe.Int64):Float return (int.high * 4294967296. + (int.low >>> 0)); // thanks stack overflow
	
	public override function load(location:Location, ?options:Array<String>):Bool
	{
		captions.empty();
		
		if (location is String)
		{
			final srtPath:String = '${location.withoutExtension()}.srt';
			
			if (FunkinAssets.exists(srtPath))
			{
				final srt:String = FunkinAssets.getContent(srtPath);
				
				captions.preload(FunkinCaption.parseSrt(srt));
				
				#if VERBOSE_LOGS trace('loaded srt $srtPath'); #end
			}
		}
		
		return super.load(location, options);
	}
	
	override function destroy()
	{
		if (instances.contains(this)) instances.remove(this);
		
		if (bitmap != null)
		{
			bitmap.stop();
			
			bitmap.onEndReached.removeAll();
			bitmap.onFormatSetup.removeAll();
			bitmap.onOpening.removeAll();
			
			if (FlxG.signals.focusGained.has(bitmap.resume)) FlxG.signals.focusGained.remove(bitmap.resume);
			if (FlxG.signals.focusLost.has(bitmap.pause)) FlxG.signals.focusLost.remove(bitmap.pause);
		}
		
		super.destroy();
	}
	
	/**
	 * Iterates over `FunkinVideoSprite.instances` and calls a function on them
	 */
	public static function forEach(func:FunkinVideoSprite->Void)
	{
		for (video in instances)
			if (video != null) func(video);
	}
	
	/**
	 * Iterates over `FunkinVideoSprite.instances` and calls a function on them
	 */
	public static function forEachAlive(func:FunkinVideoSprite->Void)
	{
		for (video in instances)
			if (video != null && video.exists && video.alive) func(video);
	}
}
#end
