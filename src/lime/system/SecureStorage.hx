package lime.system;

import haxe.io.Bytes;
import lime._internal.backend.native.NativeCFFI;
import lime.app.Application;

#if !lime_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
@:access(lime._internal.backend.native.NativeCFFI)
class SecureStorage
{
	public static var isSupported(get, never):Bool;

	public static function clear():Bool
	{
		#if (lime_cffi && !macro)
		var id = __id();
		if (id == null || !isSupported) return false;
		return NativeCFFI.lime_secure_storage_clear(id, __directory());
		#else
		return false;
		#end
	}

	public static function get(key:String):Bytes
	{
		#if (lime_cffi && !macro)
		var id = __id();
		if (id == null || !__isKey(key) || !isSupported) return null;

		// Null for a key with no value, and empty Bytes for an empty value
		var bytes = Bytes.alloc(0);
		if (NativeCFFI.lime_secure_storage_get(id, __directory(), key, bytes) != null) return bytes;
		#end

		return null;
	}

	public static function remove(key:String):Bool
	{
		#if (lime_cffi && !macro)
		var id = __id();
		if (id == null || !__isKey(key) || !isSupported) return false;
		return NativeCFFI.lime_secure_storage_remove(id, __directory(), key);
		#else
		return false;
		#end
	}

	public static function set(key:String, value:Bytes):Bool
	{
		#if (lime_cffi && !macro)
		var id = __id();
		if (id == null || !__isKey(key) || value == null || !isSupported) return false;
		return NativeCFFI.lime_secure_storage_set(id, __directory(), key, value);
		#else
		return false;
		#end
	}

	// Where Windows keeps a file for each value, which the other systems don't need
	@:noCompletion private static function __directory():String
	{
		#if (windows && !winrt)
		var storage = System.applicationStorageDirectory;
		return storage != null ? storage + "SecureStorage" : null;
		#else
		return null;
		#end
	}

	// The application's package name, which is set just after the application is made
	@:noCompletion private static function __id():String
	{
		if (Application.current == null) return null;

		var id = Application.current.meta.get("packageName");
		return id != null && id != "" ? id : null;
	}

	// A key with a zero in it would be cut short where a system takes keys as C strings
	@:noCompletion private static inline function __isKey(key:String):Bool
	{
		return key != null && key != "" && key.indexOf("\x00") == -1;
	}

	// Get & Set Methods

	private static function get_isSupported():Bool
	{
		#if (lime_cffi && !macro)
		return NativeCFFI.lime_secure_storage_is_supported();
		#else
		return false;
		#end
	}
}
