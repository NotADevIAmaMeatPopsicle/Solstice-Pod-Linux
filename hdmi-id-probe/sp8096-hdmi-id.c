// SPDX-License-Identifier: GPL-2.0-only
/* Temporary, read-only SP8096 HDMI bridge identification diagnostic. */
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/module.h>

static int sp8096_read(struct i2c_client *client, u16 reg, u8 *data, u16 len)
{
	u8 address[] = { reg >> 8, reg & 0xff };
	struct i2c_msg msgs[] = {
		{ .addr = client->addr, .len = sizeof(address), .buf = address },
		{ .addr = client->addr, .flags = I2C_M_RD, .len = len, .buf = data },
	};
	int ret = i2c_transfer(client->adapter, msgs, ARRAY_SIZE(msgs));

	return ret == ARRAY_SIZE(msgs) ? 0 : ret < 0 ? ret : -EIO;
}

static int sp8096_hdmi_id_probe(struct i2c_client *client)
{
	struct gpio_desc *reset;
	u8 id[2], status;
	int ret;

	if (client->addr != 0x0f || !i2c_check_functionality(client->adapter, I2C_FUNC_I2C))
		return -ENODEV;
	reset = devm_gpiod_get(&client->dev, "reset", GPIOD_OUT_HIGH);
	if (IS_ERR(reset))
		return dev_err_probe(&client->dev, PTR_ERR(reset), "reset GPIO\n");
	usleep_range(1000, 2000);
	gpiod_set_value_cansleep(reset, 0);
	msleep(30);
	ret = sp8096_read(client, 0, id, sizeof(id));
	if (ret)
		return dev_err_probe(&client->dev, ret, "bridge ID read\n");
	dev_info(&client->dev, "bridge ID bytes %02x %02x\n", id[0], id[1]);
	if (id[0] != 0x00 || id[1] != 0x47)
		return -ENODEV;
	ret = sp8096_read(client, 0x8520, &status, 1);
	if (ret)
		return dev_err_probe(&client->dev, ret, "status read\n");
	dev_info(&client->dev, "uninitialized SYS_STATUS 0x%02x\n", status);
	return 0;
}

static const struct of_device_id sp8096_hdmi_id_of_match[] = {
	{ .compatible = "mersive,sp8096-hdmi-id-probe" },
	{ }
};
MODULE_DEVICE_TABLE(of, sp8096_hdmi_id_of_match);

static struct i2c_driver sp8096_hdmi_id_driver = {
	.driver = {
		.name = "sp8096-hdmi-id",
		.of_match_table = sp8096_hdmi_id_of_match,
	},
	.probe = sp8096_hdmi_id_probe,
};
module_i2c_driver(sp8096_hdmi_id_driver);
MODULE_DESCRIPTION("SP8096 HDMI bridge identification diagnostic");
MODULE_LICENSE("GPL");
