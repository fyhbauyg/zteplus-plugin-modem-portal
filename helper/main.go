// SPDX-License-Identifier: MIT
//
// modem-superpass reads the Web super-admin credentials from FiberHome
// HG6145D/HG6145D1 (China Mobile) optical modems through the factory CLI:
//
//   GET /cgi-bin/telnetenable.cgi?telnetenable=1&key=<MAC12>
//   telnet admin / Fh@<last6(MAC12)>
//   load_cli factory -> show admin_name -> show admin_pwd
package main

import (
	"bufio"
	"bytes"
	"flag"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"regexp"
	"strings"
	"time"
)

func normalizeMAC(raw string) (string, error) {
	var b strings.Builder
	for _, r := range strings.ToUpper(raw) {
		switch {
		case r >= '0' && r <= '9':
			b.WriteRune(r)
		case r >= 'A' && r <= 'F':
			b.WriteRune(r)
		case r == ':' || r == '-' || r == ' ' || r == '.':
			// separators ignored
		default:
			return "", fmt.Errorf("MAC 含有非法字符 %q", r)
		}
	}
	if b.Len() != 12 {
		return "", fmt.Errorf("MAC 应为 12 位十六进制，当前为 %d 位", b.Len())
	}
	return b.String(), nil
}

func httpGet(url string) (int, string, error) {
	req, err := http.NewRequest(http.MethodGet, url, nil)
	if err != nil {
		return 0, "", err
	}
	req.Header.Set("User-Agent", "Mozilla/5.0 (compatible; modem-portal/1.2)")
	client := &http.Client{Timeout: 8 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return 0, "", err
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 1024))
	return resp.StatusCode, string(body), nil
}

func cleanText(s string) string {
	var b strings.Builder
	for _, r := range s {
		if r == '\n' || r == '\r' || r == '\t' || (r >= 0x20 && r <= 0x7e) {
			b.WriteRune(r)
		}
	}
	return b.String()
}

func readUntil(conn net.Conn, r *bufio.Reader, needle string, timeout time.Duration) (string, error) {
	var out bytes.Buffer
	lowerNeedle := strings.ToLower(needle)
	buf := make([]byte, 2048)
	deadline := time.Now().Add(timeout)
	for {
		_ = conn.SetReadDeadline(deadline)
		n, err := r.Read(buf)
		if n > 0 {
			out.Write(buf[:n])
			if strings.Contains(strings.ToLower(out.String()), lowerNeedle) {
				return out.String(), nil
			}
		}
		if err != nil {
			return out.String(), err
		}
	}
}

func send(conn net.Conn, s string) error {
	_, err := conn.Write([]byte(s))
	return err
}

func main() {
	ip := flag.String("ip", "192.168.10.1", "光猫管理地址")
	telnetPort := flag.Int("telnet-port", 23, "Telnet 端口")
	macRaw := flag.String("mac", "", "光猫管理口 MAC")
	timeout := flag.Duration("timeout", 8*time.Second, "每步等待超时")
	flag.Parse()

	mac12, err := normalizeMAC(*macRaw)
	if err != nil {
		fmt.Fprintln(os.Stderr, "MAC 配置错误:", err)
		os.Exit(2)
	}
	last6 := mac12[len(mac12)-6:]
	telnetPassword := "Fh@" + last6
	base := "http://" + *ip

	enableURL := base + "/cgi-bin/telnetenable.cgi?telnetenable=1&key=" + mac12
	disableURL := base + "/cgi-bin/telnetenable.cgi?telnetenable=0&key=" + mac12

	disableTelnet := func() {
		if status, _, err := httpGet(disableURL); err == nil {
			fmt.Printf("已请求关闭光猫 Telnet（HTTP %d）\n", status)
		}
	}

	status, body, err := httpGet(enableURL)
	if err != nil {
		fmt.Fprintln(os.Stderr, "请求开启光猫 Telnet 失败:", err)
		os.Exit(3)
	}
	if status == http.StatusOK {
		fmt.Println("已请求开启光猫 Telnet（HTTP 200）")
	} else {
		fmt.Printf("开启光猫 Telnet 返回 HTTP %d：%s\n", status, strings.TrimSpace(cleanText(body)))
	}

	addr := net.JoinHostPort(*ip, fmt.Sprint(*telnetPort))
	conn, err := net.DialTimeout("tcp", addr, *timeout)
	if err != nil {
		fmt.Fprintln(os.Stderr, "连接光猫 Telnet 失败:", err)
		disableTelnet()
		os.Exit(3)
	}
	defer conn.Close()
	rd := bufio.NewReader(conn)

	var transcript strings.Builder
	step := func(needle string) bool {
		s, e := readUntil(conn, rd, needle, *timeout)
		transcript.WriteString(s)
		return e == nil
	}
	fail := func(format string, args ...any) {
		fmt.Fprintf(os.Stderr, format+"\n", args...)
		fmt.Println("---- Telnet 原始输出（已过滤控制字符）----")
		fmt.Println(cleanText(transcript.String()))
		fmt.Println("---- END ----")
		disableTelnet()
		os.Exit(1)
	}

	if !step("login:") {
		fail("未等到登录提示（login:）。")
	}
	if err := send(conn, "admin\r\n"); err != nil {
		fail("发送用户名失败: %v", err)
	}
	if !step("Password:") {
		fail("未等到密码提示（Password:）。")
	}
	if err := send(conn, telnetPassword+"\r\n"); err != nil {
		fail("发送密码失败: %v", err)
	}
	if !step("#") {
		fail("登录后未看到命令提示符。")
	}
	if err := send(conn, "load_cli factory\r\n"); err != nil {
		fail("发送 load_cli factory 失败: %v", err)
	}
	if !step("factorydir#") {
		fail("未进入工厂模式（factorydir#）。")
	}
	if err := send(conn, "show admin_name\r\n"); err != nil {
		fail("发送 show admin_name 失败: %v", err)
	}
	if !step("factorydir#") {
		fail("读取 admin_name 后未回到提示符。")
	}
	if err := send(conn, "show admin_pwd\r\n"); err != nil {
		fail("发送 show admin_pwd 失败: %v", err)
	}
	if !step("factorydir#") {
		fail("读取 admin_pwd 后未回到提示符。")
	}
	_ = send(conn, "exit\r\n")
	_ = conn.Close()

	all := transcript.String()
	nameRe := regexp.MustCompile(`(?i)admin_name\s*=\s*([^\s\r\n]+)`)
	pwdRe := regexp.MustCompile(`(?i)admin_pwd\s*=\s*([^\s\r\n]+)`)
	name := nameRe.FindStringSubmatch(all)
	pwd := pwdRe.FindStringSubmatch(all)

	disableTelnet()
	if len(name) < 2 || len(pwd) < 2 || name[1] == "" || pwd[1] == "" {
		fmt.Fprintln(os.Stderr, "未解析到 admin_name / admin_pwd。")
		fmt.Println("---- Telnet 原始输出（已过滤控制字符）----")
		fmt.Println(cleanText(all))
		fmt.Println("---- END ----")
		os.Exit(1)
	}
	fmt.Println("读取成功：")
	fmt.Println("超管账号:", name[1])
	fmt.Println("超管密码:", pwd[1])
}
