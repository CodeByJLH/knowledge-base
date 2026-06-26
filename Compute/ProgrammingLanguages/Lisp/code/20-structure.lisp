;; 定义一个名为 ship 的结构体
#|
当你运行这段代码时，Lisp 背后为你偷偷做了很多事: 
创建了构造函数: make-ship
创建了访问函数: ship-name, ship-fuel, ship-speed
创建了类型检查器: ship-p (用来判断一个东西是不是飞船)
创建了复制函数: copy-ship
|#
(defstruct ship
  name        ; 字段1：名字
  (fuel 100)  ; 字段2：燃料 (括号表示默认值为 100)
  (speed 0))  ; 字段3：速度 (默认值为 0)

;;; 1. 创建一艘飞船 (实例化)
(defvar *my-ship* (make-ship :name "破晓号" :speed 50))

;;; 2. 访问字段的内容
(format t "船名: ~A~%" (ship-name *my-ship*))
(format t "当前燃料: ~D~%" (ship-fuel *my-ship*))

;;; 3. 修改字段的内容 (配合 setf)
(setf (ship-speed *my-ship*) 120)
(format t "加速后速度: ~D~%" (ship-speed *my-ship*))


(format t "~%[示例]~%")
;; 定义学生结构体
(defstruct student
  name
  id
  (score 0))

;; 创建两个学生对象
(defvar *s1* (make-student :name "小明" :id 101 :score 95))
(defvar *s2* (make-student :name "小红" :id 102 :score 98))

;; 定义一个打印函数，接收结构体作为参数
(defun print-report (s)
  (format t "学号[~D] 姓名:~A 成绩:~D~%" 
          (student-id s) 
          (student-name s) 
          (student-score s)))

(print-report *s1*)
(print-report *s2*)

;; 检查一下
(if (student-p *s1*)
    (format t "~A 确实是一个学生。~%" (student-name *s1*)))