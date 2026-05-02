package telegram

import (
	"log"

	tele "gopkg.in/telebot.v3"
)

func (c *Client) Auth() error {
	b, err := tele.NewBot(tele.Settings{
		Token:  c.bot.Token,
		Poller: c.bot.Poller,
	})
	if err != nil {
		return err
	}
	log.Printf("Token: %s", b.Token)
	user := b.Me
	c.bot = b
	log.Printf("Authorized on account %s", user.Username)
	return nil
}
