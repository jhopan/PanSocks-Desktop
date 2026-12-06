//go:build (linux || darwin || windows) && cgo

package main

import (
	"image"
	"image/color"

	"gioui.org/app"
	"gioui.org/layout"
	"gioui.org/op"
	"gioui.org/op/clip"
	"gioui.org/op/paint"
	"gioui.org/unit"
	"gioui.org/widget"
	"gioui.org/widget/material"
)

// Palet: 4 warna. Gio tidak punya dark mode otomatis, dan latar jendela harus
// dicat sendiri (paint.Fill) - kalau tidak, jendela tetap putih.
var (
	palet = material.Palette{
		Bg:         color.NRGBA{R: 0x10, G: 0x12, B: 0x16, A: 0xff},
		Fg:         color.NRGBA{R: 0xe8, G: 0xea, B: 0xed, A: 0xff},
		ContrastBg: color.NRGBA{R: 0x2d, G: 0x7d, B: 0xd2, A: 0xff},
		ContrastFg: color.NRGBA{R: 0xff, G: 0xff, B: 0xff, A: 0xff},
	}
	abu   = color.NRGBA{R: 0x8b, G: 0x93, B: 0x9e, A: 0xff}
	hijau = color.NRGBA{R: 0x3d, G: 0xc9, B: 0x7a, A: 0xff}
	merah = color.NRGBA{R: 0xe5, G: 0x6b, B: 0x6b, A: 0xff}
	pink  = color.NRGBA{R: 0xf0, G: 0x6c, B: 0xa8, A: 0xff}
)

// widget (satu instance, satu jendela)
var (
	win                            *app.Window
	ops                            op.Ops
	edHost, edPort, edUser, edPass widget.Editor
	btnTombol, btnInfoDev          widget.Clickable
	btnTelegram, btnWebsite        widget.Clickable
	btnTutupInfo                   widget.Clickable
	btnMenu, btnTutupMenu          widget.Clickable
	saklarPing                     widget.Bool
	tampilInfo, menuTerbuka        bool
)

// form menggambar isi utama: 4 field, tombol, status + menu titik tiga.
func form(gtx layout.Context, th *material.Theme) {
	if btnTombol.Clicked(gtx) {
		aksiTombol()
	}
	if saklarPing.Update(gtx) {
		simpanSetelan()
		terapkanPing()
	}
	if btnMenu.Clicked(gtx) {
		menuTerbuka = !menuTerbuka
		win.Invalidate()
	}
	if menuTerbuka {
		if btnTutupMenu.Clicked(gtx) {
			menuTerbuka = false
			win.Invalidate()
		}
		if btnInfoDev.Clicked(gtx) {
			menuTerbuka = false
			tampilInfo = true
			win.Invalidate()
		}
	}

	mu.Lock()
	pesan, warna, cek, jalan := pesanStatus, warnaStatus, sedangCek, en.Running()
	mu.Unlock()

	// Saat tunnel hidup, status diambil dari engine (termasuk hasil ping).
	if jalan {
		pesan, warna = en.Status(), hijau
	}
	nama := "Connect"
	switch {
	case cek:
		nama = "Sedang cek..."
	case jalan:
		nama = "Disconnect"
	}

	layout.UniformInset(unit.Dp(20)).Layout(gtx, func(gtx layout.Context) layout.Dimensions {
		baris := []layout.FlexChild{
			// Judul + versi/kredit di bawahnya + tombol menu titik tiga di kanan.
			layout.Rigid(func(gtx layout.Context) layout.Dimensions {
				return layout.Flex{Axis: layout.Horizontal, Alignment: layout.Middle}.Layout(gtx,
					layout.Rigid(func(gtx layout.Context) layout.Dimensions {
						return layout.Flex{Axis: layout.Vertical}.Layout(gtx,
							layout.Rigid(material.Label(th, unit.Sp(15), "PanSocks").Layout),
							layout.Rigid(teks(th, 10, pink, "by jhopanstore - v"+appVersion)),
						)
					}),
					layout.Flexed(1, func(gtx layout.Context) layout.Dimensions {
						return layout.Dimensions{Size: image.Pt(gtx.Constraints.Max.X, 0)}
					}),
					layout.Rigid(btnTitikTiga()),
				)
			}),
			layout.Rigid(spacer(unit.Dp(14))),
			layout.Rigid(row(th, "Host", material.Editor(th, &edHost, "IP server").Layout)),
			layout.Rigid(row(th, "Port", material.Editor(th, &edPort, "1080").Layout)),
			layout.Rigid(row(th, "Username (opsional)", material.Editor(th, &edUser, "").Layout)),
			layout.Rigid(row(th, "Password (opsional)", material.Editor(th, &edPass, "").Layout)),
			layout.Rigid(teks(th, 10, abu, "Kosongkan kalau server tidak memakai login")),
			layout.Rigid(spacer(unit.Dp(12))),
			layout.Rigid(material.Button(th, &btnTombol, nama).Layout),
			layout.Rigid(spacer(unit.Dp(10))),
			layout.Rigid(teks(th, 12, warna, pesan)),
		}
		return layout.Flex{Axis: layout.Vertical}.Layout(gtx, baris...)
	})
	// Overlay digambar setelah isi form supaya berada di atasnya.
	if menuTerbuka {
		overlayMenu(gtx, th)
	}
	if tampilInfo {
		panelInfoDev(gtx, th)
	}
}

// btnTitikTiga: tombol menu (3 titik digambar manual, tidak bergantung font).
func btnTitikTiga() layout.Widget {
	return func(gtx layout.Context) layout.Dimensions {
		return btnMenu.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
			// Inset 10dp: area klik lebih besar dari titiknya sendiri.
			return layout.UniformInset(unit.Dp(10)).Layout(gtx, func(gtx layout.Context) layout.Dimensions {
				d := gtx.Dp(unit.Dp(3))
				gap := gtx.Dp(unit.Dp(3))
				for i := range 3 {
					st := op.Offset(image.Pt(0, i*(d+gap))).Push(gtx.Ops)
					cl := clip.Ellipse{Max: image.Pt(d, d)}.Push(gtx.Ops)
					paint.Fill(gtx.Ops, abu)
					cl.Pop()
					st.Pop()
				}
				return layout.Dimensions{Size: image.Pt(d, 3*d+2*gap)}
			})
		})
	}
}

// overlayMenu: lapisan klik untuk menutup + kartu menu di kanan atas.
func overlayMenu(gtx layout.Context, th *material.Theme) {
	layout.Stack{Alignment: layout.NE}.Layout(gtx,
		layout.Stacked(func(gtx layout.Context) layout.Dimensions {
			btnTutupMenu.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
				return layout.Dimensions{Size: gtx.Constraints.Max}
			})
			return layout.Dimensions{Size: gtx.Constraints.Max}
		}),
		layout.Stacked(func(gtx layout.Context) layout.Dimensions {
			return layout.Inset{Top: unit.Dp(30), Right: unit.Dp(2)}.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
				return kartuMenu(gtx, th)
			})
		}),
	)
}

// kartuMenu: latar + isi menu (saklar ping, about developer).
func kartuMenu(gtx layout.Context, th *material.Theme) layout.Dimensions {
	return widget.Border{
		Color:        color.NRGBA{R: 0x33, G: 0x38, B: 0x40, A: 0xff},
		Width:        unit.Dp(1),
		CornerRadius: unit.Dp(10),
	}.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
		mac := op.Record(gtx.Ops)
		dim := layout.UniformInset(unit.Dp(12)).Layout(gtx, func(gtx layout.Context) layout.Dimensions {
			return layout.Flex{Axis: layout.Vertical}.Layout(gtx,
				layout.Rigid(material.CheckBox(th, &saklarPing, "HTTP ping").Layout),
				layout.Rigid(spacer(unit.Dp(6))),
				layout.Rigid(func(gtx layout.Context) layout.Dimensions {
					return btnInfoDev.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
						return layout.UniformInset(unit.Dp(6)).Layout(gtx, teks(th, 13, palet.Fg, "About developer"))
					})
				}),
			)
		})
		call := mac.Stop()
		st := clip.RRect{
			Rect: image.Rectangle{Max: dim.Size},
			NE:   gtx.Dp(10), NW: gtx.Dp(10), SE: gtx.Dp(10), SW: gtx.Dp(10),
		}.Push(gtx.Ops)
		paint.Fill(gtx.Ops, color.NRGBA{R: 0x1b, G: 0x1f, B: 0x25, A: 0xff})
		st.Pop()
		call.Add(gtx.Ops)
		return dim
	})
}

// row: label kecil di atas field.
func row(th *material.Theme, name string, field layout.Widget) layout.Widget {
	return func(gtx layout.Context) layout.Dimensions {
		return layout.Flex{Axis: layout.Vertical}.Layout(gtx,
			layout.Rigid(teks(th, 11, abu, name)),
			layout.Rigid(field),
			layout.Rigid(spacer(unit.Dp(6))),
		)
	}
}

func teks(th *material.Theme, sp unit.Sp, c color.NRGBA, s string) layout.Widget {
	l := material.Label(th, sp, s)
	l.Color = c
	return l.Layout
}

func spacer(h unit.Dp) layout.Widget {
	return func(gtx layout.Context) layout.Dimensions { return layout.Spacer{Height: h}.Layout(gtx) }
}

func spacerWidth(w unit.Dp) layout.Widget {
	return func(gtx layout.Context) layout.Dimensions { return layout.Spacer{Width: w}.Layout(gtx) }
}

// panelInfoDev menggambar panel overlay di tengah jendela dengan info developer.
func panelInfoDev(gtx layout.Context, th *material.Theme) {
	if btnTelegram.Clicked(gtx) {
		bukaURL("https://t.me/jhopan_05")
		tampilInfo = false
	}
	if btnWebsite.Clicked(gtx) {
		bukaURL("https://jhopanstore.my.id")
		tampilInfo = false
	}
	if btnTutupInfo.Clicked(gtx) {
		tampilInfo = false
	}

	// Latar gelap semi-transparan menutupi form.
	paint.Fill(gtx.Ops, color.NRGBA{R: 0, G: 0, B: 0, A: 0xb0})

	// Layout vertikal full-screen: X di atas, konten di tengah
	layout.Flex{Axis: layout.Vertical}.Layout(gtx,
		// Baris atas: X di kanan
		layout.Rigid(func(gtx layout.Context) layout.Dimensions {
			return layout.Flex{Axis: layout.Horizontal}.Layout(gtx,
				layout.Flexed(1, func(gtx layout.Context) layout.Dimensions {
					return layout.Inset{Top: unit.Dp(8), Right: unit.Dp(8)}.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
						return layout.E.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
							btn := material.Button(th, &btnTutupInfo, "Tutup")
							btn.Color = abu
							btn.Background = color.NRGBA{R: 0x30, G: 0x30, B: 0x30, A: 0xff}
							return btn.Layout(gtx)
						})
					})
				}),
			)
		}),
		// Konten tengah
		layout.Flexed(1, func(gtx layout.Context) layout.Dimensions {
			return layout.Center.Layout(gtx, func(gtx layout.Context) layout.Dimensions {
				return layout.Flex{Axis: layout.Vertical, Alignment: layout.Middle}.Layout(gtx,
					layout.Rigid(teks(th, 18, pink, "JhopanStore")),
					layout.Rigid(spacer(unit.Dp(6))),
					layout.Rigid(teks(th, 12, abu, "v"+appVersion)),
					layout.Rigid(spacer(unit.Dp(24))),
					layout.Rigid(func(gtx layout.Context) layout.Dimensions {
						return layout.Flex{Axis: layout.Horizontal, Spacing: layout.SpaceSides}.Layout(gtx,
							layout.Rigid(material.Button(th, &btnTelegram, "Telegram").Layout),
							layout.Rigid(spacerWidth(unit.Dp(8))),
							layout.Rigid(material.Button(th, &btnWebsite, "Website").Layout),
						)
					}),
				)
			})
		}),
	)
}
