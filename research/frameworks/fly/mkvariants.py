# Make 4.1.0 source trees with one Process.warmup change undone each: /data/v/<name>/ruby
import os, subprocess, sys
src = "/data/r41/ruby"
def tree(name):
    d = f"/data/v/{name}/ruby"
    if not os.path.isdir(d):
        os.makedirs(os.path.dirname(d), exist_ok=True)
        subprocess.check_call(["cp", "-a", src, d])
    return d
def edit(path, old, new):
    s = open(path).read(); assert s.count(old) == 1, (path, old[:60]); open(path, "w").write(s.replace(old, new))
names = sys.argv[1:]
if "alloc" in names:  # 042e2bfd39 Process.warmup: recompute allocatable_bytes
    f = tree("alloc") + "/gc/default/default.c"
    edit(f, """    rb_objspace_t *objspace = objspace_ptr;

    rb_gc_impl_each_objects(objspace, gc_set_candidate_object_i, objspace_ptr);""",
            """    rb_objspace_t *objspace = objspace_ptr;

    size_t orig_total_slots = objspace_available_slots(objspace);
    size_t orig_allocatable_bytes = objspace->heap_pages.allocatable_bytes;

    rb_gc_impl_each_objects(objspace, gc_set_candidate_object_i, objspace_ptr);""")
    edit(f, """    GC_ASSERT(objspace->heap_pages.allocatable_bytes == 0);
    for (int i = 0; i < HEAP_COUNT; i++) {
        rb_heap_t *heap = &heaps[i];
        heap_allocatable_bytes_expand(objspace, heap, heap->empty_slots, heap->total_slots, heap->slot_size);
    }""", """    objspace->heap_pages.allocatable_bytes = orig_allocatable_bytes;
    size_t total_slots = objspace_available_slots(objspace);
    if (orig_total_slots > total_slots) {
        objspace->heap_pages.allocatable_bytes += (orig_total_slots - total_slots) * heaps[0].slot_size;
    }""")
if "pool" in names:  # 571c41d084 Call page_pool_reclaim during Process.warmup
    edit(tree("pool") + "/gc/default/default.c", """    if (rb_gc_single_objspace_p()) {
        page_pool_reclaim_major(global_objspace);
    }
    GC_ASSERT(heap_pages_freeable_pages == 0);""", """    GC_ASSERT(heap_pages_freeable_pages == 0);""")
if "err" in names:  # 201dece9d7 Eager load the error decoration gems from Process.warmup
    edit(tree("err") + "/process.c", "    rb_eager_load_detailed_message_extension();\n", "")
for name, sha in (("weak", "047fd5e8fb"), ("ment", "a8dd2e665e")):
    if name in names:
        subprocess.check_call(["git", "-C", tree(name), "apply", "-R", "--exclude=test/*", f"/data/{sha}.diff"])
print("ok", names)
