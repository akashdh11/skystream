#if DEBUG
  import Foundation

  /// What the engines hold at this moment, counted from outside of them: neither engine tells by itself what it has left
  /// behind. Only the tests ask.
  enum Remains {
    /// How many objects there are of each class whose name `isWanted`. Only classes that the app knows by then.
    static func objects(where isWanted: (String) -> Bool) -> [String: Int] {
      var names: [UInt: String] = [:]
      var size: UInt32 = 0
      if let classes = objc_copyClassList(&size) {
        // Read as plain numbers: some of the system's own classes end the app when Swift holds them.
        let list = UnsafeRawPointer(classes).assumingMemoryBound(to: UInt.self)
        for i in 0..<Int(size) {
          let name = String(cString: class_getName(unsafeBitCast(list[i], to: AnyClass.self)))
          if isWanted(name) { names[list[i]] = name }
        }
        free(UnsafeMutableRawPointer(mutating: list))
      }
      let heap = Heap.firstWords()
      defer { heap.deallocate() }
      var counts: [String: Int] = [:]
      for word in heap { if let name = names[word & Heap.classMask] { counts[name, default: 0] += 1 } }
      return counts
    }

    /// The app's footprint, which the system holds against it, and what of its memory is in use. Malloc keeps what is
    /// freed, and macOS leaves that with an app until somebody needs it, so the footprint rises though nothing is lost.
    ///
    /// What is free can't be taken off the footprint: pages that malloc has offered to the system and then used again
    /// are missing there.
    static func memory() -> [String: Int] {
      var info = task_vm_info_data_t()
      var size = words(in: task_vm_info_data_t.self)
      _ = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
          task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &size)
        }
      }
      let footprint = Int(info.phys_footprint)
      let pictures = footprint - Int(info.internal) - Int(info.compressed)
      return ["footprint": footprint, "held": givenOutByMalloc() + besideMalloc() + pictures, "pictures": pictures]
    }

    private static func givenOutByMalloc() -> Int {
      var all = malloc_statistics_t()
      malloc_zone_statistics(nil, &all)
      return all.size_in_use
    }

    /// What has been written to, compressed or not, and neither belongs to malloc nor to a picture.
    private static func besideMalloc() -> Int {
      let others = Set(VM_MEMORY_MALLOC...VM_MEMORY_MALLOC_HUGE).union(
        VM_MEMORY_REALLOC...VM_MEMORY_MALLOC_LARGE_REUSED
      )
      .union(VM_MEMORY_MALLOC_NANO...VM_MEMORY_MALLOC_MEDIUM).union([VM_MEMORY_IOSURFACE, VM_MEMORY_IOACCELERATOR])
      return written().lazy.filter { !others.contains($0.key) }.reduce(0) { $0 + $1.value }
    }

    /// How many bytes have been written to, compressed or not, by the tag of their region (`VM_MEMORY_…`).
    static func written() -> [Int32: Int] {
      var pages: [Int32: Int] = [:]
      var (address, length, depth) = (vm_address_t(0), vm_size_t(0), natural_t(0))
      while true {
        var region = vm_region_submap_info_data_64_t()
        var size = words(in: vm_region_submap_info_data_64_t.self)
        let answer = withUnsafeMutablePointer(to: &region) {
          $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
            vm_region_recurse_64(mach_task_self_, &address, &length, &depth, $0, &size)
          }
        }
        guard answer == KERN_SUCCESS else { return pages.mapValues { $0 * Int(vm_page_size) } }
        if region.is_submap != 0 {
          depth += 1
          continue
        }
        pages[Int32(region.user_tag), default: 0] += Int(region.pages_dirtied + region.pages_swapped_out)
        address += length
      }
    }

    /// Mach counts the room for an answer in words of four bytes.
    private static func words<T>(in _: T.Type) -> mach_msg_type_number_t {
      mach_msg_type_number_t(MemoryLayout<T>.size / MemoryLayout<integer_t>.size)
    }

    /// Of each socket for the internet its own port and the other side's, 0 for one that listens.
    static func sockets() -> [String] {
      (0..<getdtablesize()).compactMap { file in
        guard let own = port(file, getsockname) else { return nil }
        return "\(own)>\(port(file, getpeername) ?? 0)"
      }
    }

    private static func port(
      _ file: Int32, _ ask: (Int32, UnsafeMutablePointer<sockaddr>?, UnsafeMutablePointer<socklen_t>?) -> Int32
    ) -> UInt16? {
      var address = sockaddr_storage()
      var size = socklen_t(MemoryLayout<sockaddr_storage>.size)
      let answer = withUnsafeMutablePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ask(file, $0, &size) }
      }
      guard answer == 0, [AF_INET, AF_INET6].contains(Int32(address.ss_family)) else { return nil }
      // It lies at the same place in both kinds of address.
      return withUnsafeBytes(of: address) { UInt16(bigEndian: $0.load(fromByteOffset: 2, as: UInt16.self)) }
    }

    /// The names of the threads that have one.
    static func threads() -> [String] {
      var list: thread_act_array_t?
      var size: mach_msg_type_number_t = 0
      guard task_threads(mach_task_self_, &list, &size) == KERN_SUCCESS, let list else { return [] }
      defer {
        for i in 0..<Int(size) { mach_port_deallocate(mach_task_self_, list[i]) }
        let bytes = vm_size_t(Int(size) * MemoryLayout<thread_act_t>.stride)
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: list)), bytes)
      }
      return (0..<Int(size)).compactMap { i in
        guard let thread = pthread_from_mach_thread_np(list[i]) else { return nil }
        var name = [CChar](repeating: 0, count: 64)
        guard pthread_getname_np(thread, &name, name.count) == 0, name[0] != 0 else { return nil }
        return String(cString: name)
      }
    }
  }

  /// The first word of everything that malloc has given out. In an object that is its class.
  private enum Heap {
    static let classMask: UInt = {
      let mask = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "objc_debug_isa_class_mask")
      return mask?.load(as: UInt.self) ?? ~7
    }()

    private struct Taken { var words: UnsafeMutablePointer<UInt>, count: Int, room: Int }

    /// While a zone is locked nobody can get memory, not even this. So all it needs is there before, and it has run once.
    static func firstWords() -> UnsafeMutableBufferPointer<UInt> {
      var room = 1 << 20
      while true {
        let words = UnsafeMutablePointer<UInt>.allocate(capacity: room)
        let taken = UnsafeMutablePointer<Taken>.allocate(capacity: 1)
        taken.initialize(to: Taken(words: words, count: 0, room: room))
        var word: UInt = 0
        withUnsafeMutablePointer(to: &word) {
          var range = vm_range_t(address: UInt(bitPattern: $0), size: 16)
          note(mach_task_self_, taken, 0, &range, 1)
        }
        taken.pointee.count = 0
        var zones: UnsafeMutablePointer<vm_address_t>?
        var size: UInt32 = 0
        malloc_get_all_zones(mach_task_self_, { Heap.read($0, $1, $2, $3) }, &zones, &size)
        for i in 0..<Int(size) {
          guard let zone = zones.flatMap({ UnsafeMutablePointer<malloc_zone_t>(bitPattern: UInt($0[i])) }),
            let look = zone.pointee.introspect
          else { continue }
          look.pointee.force_lock(zone)
          _ = look.pointee.enumerator(
            mach_task_self_, taken, UInt32(MALLOC_PTR_IN_USE_RANGE_TYPE), UInt(bitPattern: zone),
            { Heap.read($0, $1, $2, $3) }, { Heap.note($0, $1, $2, $3, $4) })
          look.pointee.force_unlock(zone)
        }
        let count = taken.pointee.count
        taken.deallocate()
        if count <= room { return UnsafeMutableBufferPointer(start: words, count: count) }
        words.deallocate()
        room = count * 2
      }
    }

    /// The zones lie in this process, so nothing has to be copied.
    private static func read(
      _: task_t, _ address: vm_address_t, _: vm_size_t, _ local: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
    ) -> kern_return_t {
      local?.pointee = UnsafeMutableRawPointer(bitPattern: UInt(address))
      return KERN_SUCCESS
    }

    private static func note(
      _: task_t, _ context: UnsafeMutableRawPointer?, _: UInt32, _ ranges: UnsafeMutablePointer<vm_range_t>?,
      _ count: UInt32
    ) {
      guard let ranges, let taken = context?.assumingMemoryBound(to: Taken.self) else { return }
      var i = 0
      while i < Int(count) {
        if ranges[i].size >= 16 {
          if taken.pointee.count < taken.pointee.room, let word = UnsafePointer<UInt>(bitPattern: ranges[i].address) {
            taken.pointee.words[taken.pointee.count] = word.pointee
          }
          taken.pointee.count += 1
        }
        i += 1
      }
    }
  }
#endif
