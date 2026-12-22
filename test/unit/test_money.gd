extends GutTest
## Запись денег (docs/gameplay/economy.md, «Валюта»).


func test_amount() -> void:
	assert_eq(Money.text(150), "$150")
	assert_eq(Money.text(0), "$0")
	assert_eq(Money.text(-20), "-$20", "знак минуса — перед валютой")


func test_delta() -> void:
	assert_eq(Money.delta(60), "+$60")
	assert_eq(Money.delta(-200), "-$200")
