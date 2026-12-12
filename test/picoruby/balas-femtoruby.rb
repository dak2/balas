# ホスト用 FemtoRuby（mruby/c VM）のビルド設定。
# picoruby の build_config/femtoruby-test.rb から、テスト用 gem を除いたもの。
# PICORB_INT64 で 64bit Integer にする（設計書 10.1、Q-4）。
MRuby::Build.new do |conf|
  conf.toolchain

  conf.cc.defines << "PICORB_PLATFORM_POSIX"
  conf.cc.defines << "PICORB_INT64"
  conf.cc.defines << "MRBC_TICK_UNIT=4"
  conf.cc.defines << "MRBC_TASK_SCHEDULER_HOOK"
  conf.cc.defines << "MRBC_TIMESLICE_TICK_COUNT=3"
  conf.cc.defines << "MRBC_USE_STRING_UTF8"
  conf.cc.defines << "MAX_SYMBOLS_COUNT=2000"

  conf.femtoruby

  conf.linker.libraries << 'ssl'
  conf.linker.libraries << 'crypto'

  conf.gembox "minimum"
  conf.gembox "core"
end
