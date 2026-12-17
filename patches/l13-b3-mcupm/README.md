# L13-B3 MCUPM DVFS patch series

- Base: `8951524d9` (B0 clock-only CPU DVFS baseline)
- Tip: `fc21c8b02` (`topic/b3-mcupm`)
- Device-verified images: `boot-l13-b3-s2h.img` (`00ecb625…`, little cluster),
  `boot-l13-b5a.img` (`7b6c777b…`, little+big cluster + EM + CPU thermal).
- The series includes the MCUPM transport, the hybrid DVFS driver, the big
  cluster opt-in policy, OPP/EM data and CPU thermal trips/cooling maps.
- Source: WSL `/path/to/ruby-linux-src` worktree; regenerated with
  `git format-patch -o patches/l13-b3-mcupm 8951524d9..fc21c8b02`.
