package external;

class Native
{
	/**
	 * Attempts to retrieve the actual task memory used by the application
	 * 
	 * Will fallback on `0.0` if it is not supported.
	 */
	public static function getTaskMemory():Float
	{
		#if cpp
		// size_t is unsigned long on Darwin; hxcpp cannot box it as Dynamic.
		// Cast the real RSS directly to double (not via Haxe Int, which is 32-bit).
		return untyped __cpp__("static_cast<double>({0})", external.memory.Memory.getCurrentUsage());
		#else
		return 0.0;
		#end
	}
}
