extends GutTest
## BalanceSim: бот проживает дни на настоящих правилах (docs/tech/testing.md, «Экономика и баланс»).
## Числа баланса не проверяем — они меняются на плейтесте; проверяем, что симуляция живая.


func test_bot_lives_through_the_first_job_week() -> void:
	var report: Dictionary = BalanceSim.run(7)
	var rows: Array = report["rows"]
	assert_eq(rows.size(), 7)
	for r: Dictionary in [rows[0], rows[1], rows[2], rows[4]]:
		assert_gt(int(r["income"]), 0, "день %d: заказ сдан и оплачен" % int(r["day"]))
	assert_eq(str(rows[3]["job"]), "side_job_4")
	assert_eq(int(rows[3]["income"]), 0, "просьба коллеги — без оплаты")
	assert_eq(str(rows[5]["job"]), "side_job_6", "цепочка заказов дошла до шестого")
	assert_eq(int(rows[5]["income"]), 0, "шестой заказ — ловушка, за него не платят")
	assert_eq(int(rows[6]["rent"]), 200, "в пятницу (день 7) аренда оплачена")
	assert_false(NeedsManager.always_on, "после симуляции потребности снова только в игре")
	assert_gt((report["summary"] as PackedStringArray).size(), 6)
