/* SPDX-License-Identifier: MIT */
import java.lang.foreign.Arena;
import java.lang.foreign.FunctionDescriptor;
import java.lang.foreign.Linker;
import java.lang.foreign.SymbolLookup;
import java.lang.foreign.ValueLayout;

class Probe {
    public static void main(String[] args) throws Throwable {
        var symbols = SymbolLookup.libraryLookup(args[0], Arena.global());
        var linker = Linker.nativeLinker();
        var init = linker.downcallHandle(symbols.find("native_init").orElseThrow(), FunctionDescriptor.of(ValueLayout.JAVA_INT));
        var answer = linker.downcallHandle(symbols.find("native_answer").orElseThrow(), FunctionDescriptor.of(ValueLayout.JAVA_INT, ValueLayout.JAVA_INT));
        int rc = (int) init.invokeExact();
        if (rc != 0) throw new AssertionError(rc);
        for (int i = 0; i < 100; ++i) {
            if ((int) answer.invokeExact(41) != 42) throw new AssertionError(i);
        }
        if ((int) answer.invokeExact(Integer.MAX_VALUE) != -2) throw new AssertionError("overflow");
        System.out.println("100 Java FFM callbacks passed");
    }
}
