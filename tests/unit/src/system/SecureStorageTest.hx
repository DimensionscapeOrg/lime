package system;

import haxe.Timer;
import haxe.io.Bytes;
import lime.system.SecureStorage;
import utest.Assert;
import utest.Async;
import utest.Test;
#if (lime_cffi && !macro)
import lime._internal.backend.native.NativeCFFI;
#end
#if android
import lime.system.JNI;
#end

/**
	`SecureStorage` keeps values by key, encrypted by the system, for the application's package name: in the Keychain
	on macOS and iOS, with DPAPI on Windows, through the Secret Service on Linux, and with a key in the Android Keystore
	on Android. Where the system has no such store, as in a browser, on Android before 6.0 or on Linux without a
	keyring, `isSupported` is false, and the calls keep nothing and say so, without throwing.
**/
@:access(lime._internal.backend.native.NativeCFFI)
@:access(lime.system.SecureStorage)
class SecureStorageTest extends Test
{
	public function new()
	{
		super();
	}

	// The application's package name, which the values are kept for, is set just after the application is made, and
	// the tests start in its constructor, so they start a moment later, once what an earlier run left is cleared
	public function setupClass(async:Async):Void
	{
		async.setTimeout(10000);
		Timer.delay(function()
		{
			clearUnlessChild();
			async.done();
		}, 1);
	}

	public function teardown():Void
	{
		clearUnlessChild();
	}

	// Finishes on the next tick, so the run goes on to the next class after this one's synchronous tests (#2714), as
	// AssetCacheTest.teardownClass explains
	public function teardownClass(async:Async):Void
	{
		async.setTimeout(10000);
		Timer.delay(function() async.done(), 0);
	}

	public function testTheStoreSaysWhetherTheSystemHasOne():Void
	{
		#if (js && html5)
		Assert.isFalse(SecureStorage.isSupported, "isSupported is true in a browser, which has no secure store");
		#elseif windows
		Assert.isTrue(SecureStorage.isSupported, "isSupported is false on Windows, which has DPAPI");
		#elseif (mac || ios)
		Assert.isTrue(SecureStorage.isSupported, "isSupported is false, where the system has the Keychain");
		#elseif android
		var sdk:Int = JNI.createStaticField("android/os/Build$VERSION", "SDK_INT", "I").get();
		if (sdk >= 23)
		{
			Assert.isTrue(SecureStorage.isSupported, "isSupported is false on Android API " + sdk + ", whose Keystore keeps AES keys");
		}
		else
		{
			Assert.isFalse(SecureStorage.isSupported, "isSupported is true on Android API " + sdk + ", before the Keystore kept AES keys");
		}
		#elseif linux
		if (Sys.getEnv("LIME_TEST_SECURE_STORAGE") == "1")
		{
			Assert.isTrue(SecureStorage.isSupported, "isSupported is false, where LIME_TEST_SECURE_STORAGE says a keyring runs");
		}
		else
		{
			trace("LIME_TEST_SECURE_STORAGE doesn't say a keyring runs, so isSupported (" + SecureStorage.isSupported
				+ ") was not checked against one");
			Assert.pass();
		}
		#else
		Assert.isFalse(SecureStorage.isSupported, "isSupported is true on a target with no secure store");
		#end
	}

	#if !(windows || mac || ios)
	public function testWithoutAStoreTheCallsKeepNothingAndSaySo():Void
	{
		if (SecureStorage.isSupported)
		{
			trace("This system has a secure store, so the calls without one were not tested");
			Assert.pass();
			return;
		}

		var value = Bytes.ofString("kept");
		Assert.isFalse(SecureStorage.set("lime-test-unsupported", value), "set() gave true without a store");
		Assert.isNull(SecureStorage.get("lime-test-unsupported"), "get() gave a value without a store");
		Assert.isFalse(SecureStorage.remove("lime-test-unsupported"), "remove() gave true without a store");
		Assert.isFalse(SecureStorage.clear(), "clear() gave true without a store");
	}
	#end

	#if (lime_cffi && !macro)
	public function testAValueIsReadBackAsItWasSet():Void
	{
		if (!hasStore("reading a value back")) return;

		var value = pattern(200, 1);
		Assert.isTrue(SecureStorage.set("lime-test-round-trip", value), "set() gave false");
		checkBytes(value, SecureStorage.get("lime-test-round-trip"), "get()");
	}

	public function testSettingAKeyAgainReplacesItsValue():Void
	{
		if (!hasStore("replacing a value")) return;

		var first = pattern(100, 1);
		var longer = pattern(3000, 2);
		var shorter = pattern(10, 3);

		Assert.isTrue(SecureStorage.set("lime-test-overwrite", first), "the first set() gave false");
		Assert.isTrue(SecureStorage.set("lime-test-overwrite", longer), "set() of a longer value gave false");
		checkBytes(longer, SecureStorage.get("lime-test-overwrite"), "get() after a longer value was set");
		Assert.isTrue(SecureStorage.set("lime-test-overwrite", shorter), "set() of a shorter value gave false");
		checkBytes(shorter, SecureStorage.get("lime-test-overwrite"), "get() after a shorter value was set");
	}

	public function testARemovedKeyIsMissingAndRemovingAMissingKeySucceeds():Void
	{
		if (!hasStore("removing a value")) return;

		Assert.isTrue(SecureStorage.set("lime-test-remove", pattern(50, 4)), "set() gave false");
		Assert.isTrue(SecureStorage.remove("lime-test-remove"), "remove() gave false");
		var after = SecureStorage.get("lime-test-remove");
		Assert.isNull(after, "get() after remove() gave " + describe(after));
		Assert.isTrue(SecureStorage.remove("lime-test-remove"), "remove() of a key that is no longer kept gave false");
		Assert.isTrue(SecureStorage.remove("lime-test-never-set"), "remove() of a key never set gave false");
	}

	public function testClearingRemovesEveryValue():Void
	{
		if (!hasStore("clearing the values")) return;

		var keys = ["lime-test-clear-a", "lime-test-clear-b", "lime-test-clear-c"];
		for (i in 0...keys.length)
		{
			Assert.isTrue(SecureStorage.set(keys[i], pattern(20 + i, i)), "set() of " + keys[i] + " gave false");
		}

		Assert.isTrue(SecureStorage.clear(), "clear() gave false");

		for (key in keys)
		{
			var after = SecureStorage.get(key);
			Assert.isNull(after, "get() of " + key + " after clear() gave " + describe(after));
		}

		Assert.isTrue(SecureStorage.clear(), "clear() with nothing kept gave false");
		Assert.isTrue(SecureStorage.set("lime-test-clear-a", pattern(5, 9)), "set() after clear() gave false");
		checkBytes(pattern(5, 9), SecureStorage.get("lime-test-clear-a"), "get() of a value set after clear()");
	}

	public function testAMissingKeyGivesNull():Void
	{
		if (!hasStore("reading a missing key")) return;

		var value = SecureStorage.get("lime-test-never-set");
		Assert.isNull(value, "get() of a key never set gave " + describe(value));
	}

	public function testBinaryValuesKeepEveryByteAndTheirZeros():Void
	{
		if (!hasStore("binary values")) return;

		// Every byte value, between zeros, so a value read as a string would lose all but the first
		var value = Bytes.alloc(260);
		value.set(0, 0);
		value.set(1, 0);
		for (i in 0...256)
		{
			value.set(i + 2, i);
		}
		value.set(258, 0);
		value.set(259, 0);

		Assert.isTrue(SecureStorage.set("lime-test-binary", value), "set() gave false");
		checkBytes(value, SecureStorage.get("lime-test-binary"), "get()");

		var zeros = Bytes.alloc(64);
		zeros.fill(0, 64, 0);
		Assert.isTrue(SecureStorage.set("lime-test-zeros", zeros), "set() of zeros gave false");
		checkBytes(zeros, SecureStorage.get("lime-test-zeros"), "get() of zeros");
	}

	public function testAValueOf64KBOrMoreIsKept():Void
	{
		if (!hasStore("a large value")) return;

		// Past Credential Manager's 2560 bytes, and past 64 KB, where a 16-bit length would wrap
		var value = pattern(64 * 1024 + 4099, 5);
		Assert.isTrue(SecureStorage.set("lime-test-large", value), "set() of " + value.length + " bytes gave false");
		checkBytes(value, SecureStorage.get("lime-test-large"), "get()");
	}

	public function testAnEmptyValueIsKeptAsEmptyNotMissing():Void
	{
		if (!hasStore("an empty value")) return;

		Assert.isTrue(SecureStorage.set("lime-test-empty", Bytes.alloc(0)), "set() of an empty value gave false");
		checkBytes(Bytes.alloc(0), SecureStorage.get("lime-test-empty"), "get() of an empty value");
	}

	public function testKeysBeyondASCIIAreKeptApart():Void
	{
		if (!hasStore("keys beyond ASCII")) return;

		// Latin, Cyrillic, CJK and one beyond the Basic Multilingual Plane, which UTF-16 keeps as a surrogate pair,
		// and keys that differ only in case or in accents
		checkKeysKeptApart(["clé", "cle", "ключ", "鍵", "🔑", "🔐", "Key", "key", "KEY"]);
	}

	public function testKeysAFileNameCouldNotHoldAreKept():Void
	{
		if (!hasStore("keys no file name could hold")) return;

		var long = new StringBuf();
		for (i in 0...1000)
		{
			long.add(String.fromCharCode(97 + i % 26));
		}

		checkKeysKeptApart([
			"a/b\\c:d*e?f\"g<h>i|j", "..", ".", "con", "NUL", " leading and trailing spaces ", "line\nbreak", long.toString(),
			long.toString() + "!"
		]);
	}

	public function testValuesDontLeakBetweenKeys():Void
	{
		if (!hasStore("values kept apart")) return;

		// Keys that are each a part of another, or differ in their last character
		var keys = ["lime-test-leak", "lime-test-leak-2", "lime-test-lea", "lime-test-leak ", "lime-test-leaK"];
		checkKeysKeptApart(keys);

		for (i in 0...keys.length)
		{
			Assert.isTrue(SecureStorage.set(keys[i], pattern(30 + i, i)), "set() of \"" + keys[i] + "\" gave false");
		}

		Assert.isTrue(SecureStorage.remove(keys[0]), "remove() gave false");
		Assert.isNull(SecureStorage.get(keys[0]), "the removed key still has a value");

		for (i in 1...keys.length)
		{
			checkBytes(pattern(30 + i, i), SecureStorage.get(keys[i]), "get() of \"" + keys[i] + "\" after \"" + keys[0] + "\" was removed");
		}
	}

	public function testAnEmptyOrNullKeyOrANullValueIsRefused():Void
	{
		if (!hasStore("refusing keys and values")) return;

		var value = Bytes.ofString("kept");

		// A key with a zero in it would be cut short where the system takes keys as C strings
		for (key in ["", null, "lime-test\x00cut"])
		{
			var name = key == null ? "a null key" : "\"" + StringTools.replace(key, "\x00", "\\0") + "\"";
			Assert.isFalse(SecureStorage.set(key, value), "set() of " + name + " gave true");
			var read = SecureStorage.get(key);
			Assert.isNull(read, "get() of " + name + " gave " + describe(read));
			Assert.isFalse(SecureStorage.remove(key), "remove() of " + name + " gave true");
		}

		var cut = SecureStorage.get("lime-test");
		Assert.isNull(cut, "the key cut at its zero has " + describe(cut));

		Assert.isTrue(SecureStorage.set("lime-test-null-value", value), "set() gave false");
		Assert.isFalse(SecureStorage.set("lime-test-null-value", null), "set() of a null value gave true");
		checkBytes(value, SecureStorage.get("lime-test-null-value"), "get() after a null value was refused");
	}

	public function testAnotherApplicationsIdSeesNoneOfTheValues():Void
	{
		#if android
		trace("Android keeps each application's values apart by its package, so another id was not tested");
		Assert.pass();
		#else
		if (!hasStore("another application's id")) return;

		var key = "lime-test-other-application";
		var value = pattern(40, 6);
		var other = "org.openfl.lime.tests.other";
		var directory = SecureStorage.__directory();

		Assert.isTrue(SecureStorage.set(key, value), "set() gave false");

		var read = NativeCFFI.lime_secure_storage_get(other, directory, key, Bytes.alloc(0));
		Assert.isNull(read, "another application's id read " + describe(read) + " set for this one's");

		Assert.isTrue(NativeCFFI.lime_secure_storage_set(other, directory, key, Bytes.ofString("other")), "set() for another id gave false");
		checkBytes(value, SecureStorage.get(key), "get() after another application's id set the same key");
		Assert.isTrue(NativeCFFI.lime_secure_storage_remove(other, directory, key), "remove() for another id gave false");
		checkBytes(value, SecureStorage.get(key), "get() after another application's id removed the same key");
		NativeCFFI.lime_secure_storage_clear(other, directory);
		#end
	}

	#if (sys && target.threaded && !hl && !mobile)
	// A HashLink copy of the application shows a dialog for a fatal error, so this is left to the other targets
	public function testAValueIsReadByALaterRunOfTheApplication():Void
	{
		var key = "lime-test-later-run";
		var value = pattern(300, 8);

		if (TestChild.isChild())
		{
			checkBytes(value, SecureStorage.get(key), "get() in a copy of the application");
			return;
		}

		if (!hasStore("reading a value in a later run")) return;

		Assert.isTrue(SecureStorage.set(key, value), "set() gave false");
		var result = TestChild.run("testAValueIsReadByALaterRunOfTheApplication");
		Assert.equals("ok", result, "in a copy of the application, " + result);
	}
	#end

	// Each key gets a value of its own, and each reads back its own after all are set
	private static function checkKeysKeptApart(keys:Array<String>):Void
	{
		for (i in 0...keys.length)
		{
			Assert.isTrue(SecureStorage.set(keys[i], pattern(16 + i, 20 + i)), "set() of \"" + keys[i] + "\" gave false");
		}

		for (i in 0...keys.length)
		{
			checkBytes(pattern(16 + i, 20 + i), SecureStorage.get(keys[i]), "get() of \"" + keys[i] + "\"");
		}
	}

	// Where the system has no store, a test of what it keeps is skipped, and says so
	private static function hasStore(test:String):Bool
	{
		if (SecureStorage.isSupported) return true;

		trace("There is no secure store here, so " + test + " was not tested");
		Assert.pass();
		return false;
	}
	#end

	private static function clearUnlessChild():Void
	{
		// A copy of the application started by a test reads what that test set
		if (SecureStorage.isSupported && !TestChild.isChild()) SecureStorage.clear();
	}

	// Bytes that differ from one place to the next and from one seed to another, with zeros among them
	private static function pattern(length:Int, seed:Int):Bytes
	{
		var bytes = Bytes.alloc(length);
		for (i in 0...length)
		{
			bytes.set(i, (i * 7 + seed * 13 + (i >> 8)) & 0xFF);
		}
		return bytes;
	}

	private static function checkBytes(expected:Bytes, actual:Bytes, what:String, ?pos:haxe.PosInfos):Void
	{
		if (actual == null)
		{
			Assert.fail(what + " gave null, where " + expected.length + " bytes were set", pos);
			return;
		}

		if (actual.length != expected.length)
		{
			Assert.fail(what + " gave " + actual.length + " bytes, where " + expected.length + " were set", pos);
			return;
		}

		for (i in 0...expected.length)
		{
			if (actual.get(i) != expected.get(i))
			{
				Assert.fail(what + " gave " + actual.get(i) + " at byte " + i + ", where " + expected.get(i) + " was set", pos);
				return;
			}
		}

		Assert.pass(null, pos);
	}

	private static function describe(bytes:Bytes):String
	{
		if (bytes == null) return "null";
		return bytes.length + " bytes" + (bytes.length > 0 ? " starting " + bytes.sub(0, Std.int(Math.min(8, bytes.length))).toHex() : "");
	}
}
