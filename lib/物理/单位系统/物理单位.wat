;; 物理单位.wat - Chym Physics 物理单位系统
;; Version: 2026.3.12 (stub)
(module
  (memory (export "memory") 1)

  (func (export "quantity_create") (param $value f64) (param $unit i32) (result i32)
    i32.const 0
    return
  )

  (func (export "quantity_add") (param $q1 i32) (param $q2 i32) (result i32)
    i32.const 0
    return
  )

  (func (export "quantity_mul") (param $q1 i32) (param $q2 i32) (result i32)
    i32.const 0
    return
  )

  (func (export "unit_meter") (result i32)
    i32.const 0
    return
  )

  (func (export "unit_kilogram") (result i32)
    i32.const 0
    return
  )

  (func (export "unit_second") (result i32)
    i32.const 0
    return
  )

  (func (export "speed_of_light") (result f64)
    f64.const 299792458.0
    return
  )
)