import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import org.squiddev.cobalt.*;
import org.squiddev.cobalt.compiler.LoadState;
import org.squiddev.cobalt.function.*;
import org.squiddev.cobalt.lib.CoreLibraries;
import org.squiddev.cobalt.lib.system.*;

/** Runs a Lua script with the Lua engine that CC: Tweaked brings along (Cobalt), for computers without a Lua of their own.
 *  java -cp cobalt.jar:. PPLua script.lua [arguments]      Adds what the engine leaves out: files, the clock, the environment.
 *  Compiled with: javac --release 17 -cp cobalt-0.9.10.jar PPLua.java */
public final class PPLua {
    static final PrintStream OUT = new PrintStream(new BufferedOutputStream(new FileOutputStream(FileDescriptor.out), 1 << 15), false);
    static boolean lineOut = false;
    static LuaTable fileMeta;

    static LuaValue str(String s) { return s == null ? Constants.NIL : ValueFactory.valueOf(s.getBytes(StandardCharsets.UTF_8)); }
    static String text(LuaValue v) throws LuaError {
        LuaString s = v.checkLuaString(); byte[] b = new byte[s.length()]; for (int i = 0; i < b.length; i++) b[i] = (byte) s.charAt(i);
        return new String(b, StandardCharsets.UTF_8); }
    static byte[] bytes(LuaValue v) throws LuaError { LuaString s = v.checkLuaString(); byte[] b = new byte[s.length()]; for (int i = 0; i < b.length; i++) b[i] = (byte) s.charAt(i); return b; }
    static Varargs fail(String why) { return ValueFactory.varargsOf(Constants.NIL, str(why)); }

    /** An open file: read as a whole when it is opened, or written through a buffer. */
    static final class Handle {
        byte[] in; int at; OutputStream out;
        LuaValue line(boolean keep) {
            if (at >= in.length) return Constants.NIL;
            int e = at; while (e < in.length && in[e] != '\n') e++;
            int to = keep && e < in.length ? e + 1 : e; LuaValue r = ValueFactory.valueOf(java.util.Arrays.copyOfRange(in, at, to)); at = Math.min(e + 1, in.length); return r; }
        LuaValue read(LuaValue how) throws LuaError {
            if (how.isNumber()) { int n = how.checkInteger(); if (at >= in.length) return n == 0 ? ValueFactory.valueOf("") : Constants.NIL;
                int e = Math.min(in.length, at + n); LuaValue r = ValueFactory.valueOf(java.util.Arrays.copyOfRange(in, at, e)); at = e; return r; }
            String h = how.isNil() ? "l" : how.checkString(); if (h.startsWith("*")) h = h.substring(1);
            switch (h.isEmpty() ? 'l' : h.charAt(0)) {
                case 'a': { LuaValue r = ValueFactory.valueOf(java.util.Arrays.copyOfRange(in, at, in.length)); at = in.length; return r; }
                case 'L': return line(true);
                case 'n': { while (at < in.length && in[at] <= ' ') at++; int e = at; while (e < in.length && "+-.0123456789eExXabcdfABCDF".indexOf(in[e]) >= 0) e++;
                    String t = new String(in, at, e - at, StandardCharsets.ISO_8859_1); at = e; try { return ValueFactory.valueOf(Double.parseDouble(t)); } catch (NumberFormatException x) { return Constants.NIL; } }
                default: return line(false); } }
    }
    static Handle handle(LuaValue v) throws LuaError { if (v instanceof LuaUserdata u && u.instance instanceof Handle h) return h; throw new LuaError("a file is needed here"); }
    static LuaValue wrap(Handle h) { return ValueFactory.userdataOf(h, fileMeta); }

    static Varargs open(LuaState s, Varargs a) throws LuaError {
        String name = text(a.arg(1)), mode = a.arg(2).isNil() ? "r" : a.arg(2).checkString(); Handle h = new Handle();
        try {
            if (mode.startsWith("r")) h.in = Files.readAllBytes(Path.of(name));
            else h.out = new BufferedOutputStream(new FileOutputStream(name, mode.startsWith("a")));
        } catch (IOException | InvalidPathException e) { return fail(name + ": No such file or directory"); }
        return wrap(h); }
    static Varargs write(LuaState s, Varargs a) throws LuaError {
        Handle h = handle(a.arg(1)); if (h.out == null) return fail("not open for writing");
        try { boolean nl = false; for (int i = 2; i <= a.count(); i++) { byte[] b = bytes(a.arg(i)); h.out.write(b); for (byte c : b) nl |= c == '\n'; }
            if (nl && lineOut && h.out == OUT) OUT.flush();
        } catch (IOException e) { return fail(String.valueOf(e.getMessage())); }
        return a.arg(1); }
    static Varargs read(LuaState s, Varargs a) throws LuaError {
        Handle h = handle(a.arg(1)); if (h.in == null) return fail("not open for reading"); if (a.count() < 2) return h.read(Constants.NIL);
        LuaValue[] r = new LuaValue[a.count() - 1]; for (int i = 0; i < r.length; i++) r[i] = h.read(a.arg(i + 2)); return ValueFactory.varargsOf(r); }
    static LuaValue close(LuaValue v) throws LuaError { Handle h = handle(v); try { if (h.out != null) { h.out.flush(); if (h.out != OUT) h.out.close(); } } catch (IOException e) { return Constants.FALSE; } return Constants.TRUE; }

    static void add(LuaState st) throws LuaError {
        LuaTable G = st.globals(), F = new LuaTable();
        RegisteredFunction.bind(F, new RegisteredFunction[] {
            RegisteredFunction.ofV("read", PPLua::read), RegisteredFunction.ofV("write", PPLua::write),
            RegisteredFunction.ofV("lines", (s, a) -> { Handle h = handle(a.arg(1)); return LibFunction.createV((s2, b) -> h.line(false)); }),
            RegisteredFunction.ofV("close", (s, a) -> close(a.arg(1))),
            RegisteredFunction.ofV("flush", (s, a) -> { Handle h = handle(a.arg(1)); try { if (h.out != null) h.out.flush(); } catch (IOException e) { return Constants.FALSE; } return a.arg(1); }),
            RegisteredFunction.ofV("setvbuf", (s, a) -> { Handle h = handle(a.arg(1)); if (h.out == OUT) lineOut = !a.arg(2).checkString().equals("full"); return Constants.TRUE; }),
            RegisteredFunction.ofV("seek", (s, a) -> { Handle h = handle(a.arg(1)); if (h.in == null) return fail("only for reading"); String w = a.arg(2).isNil() ? "cur" : a.arg(2).checkString(); int o = a.arg(3).isNil() ? 0 : a.arg(3).checkInteger();
                h.at = Math.max(0, Math.min(h.in.length, (w.equals("set") ? 0 : w.equals("end") ? h.in.length : h.at) + o)); return ValueFactory.valueOf(h.at); }) });
        fileMeta = new LuaTable(); fileMeta.rawset("__index", F); fileMeta.rawset("__name", ValueFactory.valueOf("FILE*"));
        Handle o = new Handle(); o.out = OUT; Handle e = new Handle(); e.out = System.err; LuaValue so = wrap(o);
        LuaTable io = new LuaTable();
        RegisteredFunction.bind(io, new RegisteredFunction[] { RegisteredFunction.ofV("open", PPLua::open),
            RegisteredFunction.ofV("write", (s, a) -> write(s, ValueFactory.varargsOf(so, a))), RegisteredFunction.ofV("close", (s, a) -> close(a.arg(1))),
            RegisteredFunction.ofV("popen", (s, a) -> fail("not available")),
            RegisteredFunction.ofV("lines", (s, a) -> { Varargs r = open(s, a); if (r.arg(1).isNil()) throw new LuaError(text(r.arg(2))); Handle h = handle(r.arg(1)); return LibFunction.createV((s2, b) -> h.line(false)); }) });
        io.rawset("stdout", so); io.rawset("stderr", wrap(e)); G.rawset("io", io);
        LuaTable os = new LuaTable(); long t0 = System.nanoTime();
        RegisteredFunction.bind(os, new RegisteredFunction[] {
            RegisteredFunction.ofV("getenv", (s, a) -> str(System.getenv(text(a.arg(1))))), RegisteredFunction.ofV("clock", (s, a) -> ValueFactory.valueOf((System.nanoTime() - t0) / 1e9)),
            RegisteredFunction.ofV("time", (s, a) -> ValueFactory.valueOf((double) (System.currentTimeMillis() / 1000))),
            RegisteredFunction.ofV("date", (s, a) -> str(java.time.LocalDateTime.now().format(java.time.format.DateTimeFormatter.ofPattern(!a.arg(1).isNil() && a.arg(1).checkString().contains("%H") && !a.arg(1).checkString().contains("%Y") ? "HH:mm:ss" : "yyyy-MM-dd HH:mm:ss")))),
            RegisteredFunction.ofV("exit", (s, a) -> { OUT.flush(); System.exit(a.arg(1).isNil() || a.arg(1) == Constants.TRUE ? 0 : a.arg(1) == Constants.FALSE ? 1 : a.arg(1).checkInteger()); return Constants.NIL; }),
            RegisteredFunction.ofV("remove", (s, a) -> { String n = text(a.arg(1)); return new File(n).delete() ? Constants.TRUE : fail(n + ": No such file or directory"); }),
            RegisteredFunction.ofV("rename", (s, a) -> { String n = text(a.arg(1)); return new File(n).renameTo(new File(text(a.arg(2)))) ? Constants.TRUE : fail(n + ": No such file or directory"); }),
            RegisteredFunction.ofV("tmpname", (s, a) -> { try { return str(File.createTempFile("pp", ".tmp").getPath()); } catch (IOException x) { return fail("no temporary file"); } }),
            RegisteredFunction.ofV("execute", (s, a) -> fail("not available")) });
        G.rawset("os", os);
    }

    public static void main(String[] args) throws Exception {
        int code = 0;
        Thread t = new Thread(null, () -> { int c = 0;
            try {
                LuaState st = new LuaState(); CoreLibraries.debugGlobals(st); new SystemBaseLib(ResourceLoader.FILES, InputStream.nullInputStream(), OUT).add(st); add(st);
                LuaTable arg = new LuaTable(); for (int i = 0; i < args.length; i++) arg.rawset(i, str(args[i])); st.globals().rawset("arg", arg); st.globals().rawset("PPJAVA", Constants.TRUE);
                LuaValue[] v = new LuaValue[Math.max(args.length - 1, 0)]; for (int i = 0; i < v.length; i++) v[i] = str(args[i + 1]);
                if (args.length == 0) { OUT.println("PPLua, Lua 5.3 for Protopilot (Cobalt)"); }
                else { byte[] b = Files.readAllBytes(Path.of(args[0])); LuaThread.runMain(st, LoadState.load(st, new ByteArrayInputStream(b), "@" + Path.of(args[0]).getFileName(), st.globals()), ValueFactory.varargsOf(v)); }
            } catch (LuaError e) { OUT.flush(); System.err.println("lua: " + e.getMessage()); c = 1;
            } catch (Throwable e) { OUT.flush(); e.printStackTrace(); c = 1; }
            OUT.flush(); System.out.flush(); System.exit(c);
        }, "lua", 256L << 20);
        t.start(); t.join();
    }
}
