/* SPDX-License-Identifier: MIT */
#define _GNU_SOURCE 1
#include <pthread.h>
#include <ruby.h>
#include "bridge.h"

static pthread_t owner;
static int initialized;

static VALUE answer(VALUE input) {
    return rb_funcall(rb_cObject, rb_intern("bridge_answer"), 1, input);
}

int native_init(void) {
    if (initialized)
        return initialized == 1 && pthread_equal(owner, pthread_self()) ? 0 : -1;
    pthread_attr_t attributes;
    void *base;
    size_t size;
    if (pthread_getattr_np(pthread_self(), &attributes)) return -2;
    int error = pthread_attr_getstack(&attributes, &base, &size);
    pthread_attr_destroy(&attributes);
    if (error || size < sizeof(VALUE)) return -2;
    owner = pthread_self();
    initialized = -2;
    int argc = 1;
    static char executable[] = "ruby";
    static char *arguments[] = {executable, NULL};
    char **argv = arguments;
    ruby_sysinit(&argc, &argv);
    ruby_init_stack((VALUE *)((char *)base + size) - 1);
    ruby_init();
    char program[] =
        "require 'msgpack'; require 'helper'; require 'shared';\n"
        "root = File.realpath(File.dirname(ENV.fetch('BUNDLE_GEMFILE')))\n"
        "extension = $LOADED_FEATURES.find { |f| f.end_with?('/msgpack/msgpack.so') }\n"
        "abort unless extension && File.realpath(extension).start_with?(root + '/vendor/bundle/')\n"
        "abort unless Helper.word == 'purified' && Shared.word == 'app'\n"
        "def bridge_answer(x)\n"
        "  raise RangeError unless x < 2147483647\n"
        "  bytes = MessagePack.pack([x + 1, Helper.word, Shared.word])\n"
        "  GC.start\n"
        "  MessagePack.unpack(bytes).fetch(0)\n"
        "end\n";
    char eval[] = "-e";
    char *options[] = {executable, eval, program, NULL};
    void *node = ruby_options(3, options);
    int status;
    if (!ruby_executable_node(node, &status) || ruby_exec_node(node)) return -3;
    initialized = 1;
    return 0;
}

int native_answer(int input) {
    if (initialized != 1 || !pthread_equal(owner, pthread_self())) return -1;
    int state;
    VALUE result = rb_protect(answer, INT2FIX(input), &state);
    if (state) {
        rb_set_errinfo(Qnil);
        return -2;
    }
    return FIX2INT(result);
}
