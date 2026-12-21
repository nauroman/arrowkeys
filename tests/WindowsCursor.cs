using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;

// Run the input generator independently of AutoHotkey. This window is the only
// target; native modifier, arrow and letter events pass through the installed hook.
class WindowsCursor : Form
{
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] static extern short GetKeyState(int key);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr LoadKeyboardLayout(string id, uint flags);
    [DllImport("user32.dll")] static extern uint MapVirtualKeyEx(uint code, uint type, IntPtr layout);
    readonly TextBox box = new TextBox { Multiline = true, WordWrap = false, Dock = DockStyle.Fill };
    readonly string mode, log;
    const string Sample = "alpha bravo charlie\r\nsecond line here\r\nthird line here";
    const byte Caps = 20, LeftAlt = 164, RightAlt = 165, Ctrl = 162;
    static readonly byte[] Shortcuts = {74,75,76,73,85,79,72,186}; // J K L I U O H ; on a US keyboard
    IntPtr us, layout;

    WindowsCursor(string mode, string log)
    {
        this.mode = mode; this.log = log;
        Text = "ArrowKeys cursor test"; Width = 640; Height = 200;
        Controls.Add(box);
        Shown += async delegate {
            try {
                UseLayout("00000409"); us = layout;
                Activate(); SetForegroundWindow(Handle); box.Focus();
                await Task.Delay(250);
                await Check();
                Trace("Passed " + mode);
            } catch (Exception e) { Trace(e.Message); Environment.ExitCode = 1; }
            Close();
        };
    }

    protected override void WndProc(ref Message m)
    {
        // Editors with a menu may activate it on an isolated Alt key-up.
        if (m.Msg == 0x112 && (m.WParam.ToInt64() & 0xfff0) == 0xf100) return;
        base.WndProc(ref m);
    }

    void Trace(string s) { File.AppendAllText(log, s + Environment.NewLine); }
    void UseLayout(string id)
    {
        layout = LoadKeyboardLayout(id, 1); // KLF_ACTIVATE, for this window
        if ((layout.ToInt64() & 0xffff) != Convert.ToInt64(id, 16)) throw new Exception("Keyboard layout " + id + " is missing");
    }
    // Press a key the way its keyboard does: by its place (the scan code), with the meaning that
    // place has on the current layout.
    async Task Key(byte key, bool up)
    {
        if (GetForegroundWindow() != Handle || !box.Focused) throw new Exception("The cursor probe lost focus.");
        bool extended = (key >= 35 && key <= 40) || key == RightAlt;
        uint scan = MapVirtualKeyEx(key, 0, us);
        if (Array.IndexOf(Shortcuts, key) >= 0) key = (byte)MapVirtualKeyEx(scan, 1, layout);
        keybd_event(key, (byte)scan, (up ? 2u : 0u) | (extended ? 1u : 0u), UIntPtr.Zero);
        await Task.Delay(45);
    }
    // AutoHotkey reads a layout's file the first time it sends a key on it, and holds back Alt until then.
    // That took 4 to 25 ms on a clean runner and once over 45 ms, longer than the gestures below wait;
    // from then on Alt follows Caps Lock in under 1 ms. Let that first read happen before measuring.
    async Task FirstPress() { await Key(Caps, false); await Task.Delay(400); await Key(Caps, true); }
    // Hold the modifier for the whole gesture and tap the key the given number of times.
    async Task<int> Move(byte modifier, byte key, int taps = 1)
    {
        box.SelectionStart = 27;
        box.SelectionLength = 0;
        if (modifier != 0) await Key(modifier, false);
        for (int tap = 0; tap < taps; tap++) { await Key(key, false); await Key(key, true); }
        if (modifier != 0) await Key(modifier, true);
        await Task.Delay(75);
        return box.SelectionStart;
    }
    async Task Check()
    {
        box.Text = Sample;
        if (mode == "removed") {
            if ((GetKeyState(Caps) & 1) != 0) { await Key(Caps, false); await Key(Caps, true); }
            await Key(Caps, false); await Key(Caps, true);
            await Move(0, 74);
            await Key(Caps, false); await Key(Caps, true);
            if (box.Text != Sample.Insert(27, "J") || (GetKeyState(Caps) & 1) != 0) throw new Exception("Normal Caps Lock typing did not return");
            foreach (byte letter in Shortcuts) {
                box.Text = Sample;
                await Move(LeftAlt, letter);
                if (box.SelectionStart != 27 || box.Text != Sample)
                    throw new Exception("ArrowKeys navigation survived uninstall for VK " + letter);
            }
            if (await Move(0, 37) != 26) throw new Exception("Native left arrow stopped working");
            if (await Move(Ctrl, 37) >= 27) throw new Exception("Native previous-word navigation stopped working");
            Trace("All eight former shortcuts, Caps Lock, normal arrows and Ctrl+Left passed after removal");
            return;
        }
        byte[,] directions = {{74,37,0},{75,40,0},{76,39,0},{73,38,0},
                              {85,36,0},{79,35,0},{72,37,Ctrl},{186,39,Ctrl}};
        var failures = new List<string>();
        await FirstPress();
        for (int i = 0; i < directions.GetLength(0); i++) {
            byte key = directions[i,0];
            // One tap, then three taps while Caps Lock stays held, the way people move further.
            // Alt is tapped once only: AutoHotkey puts Alt back down after the arrow only when it
            // sees the key physically held, and keybd_event input never counts as physical.
            foreach (int taps in new int[] {1, 3}) {
                int expected = await Move(directions[i,2], directions[i,1], taps);
                if (expected == 27) throw new Exception("Native reference movement failed for VK " + key);
                foreach (byte modifier in taps == 1 ? new byte[] {Caps,LeftAlt,RightAlt} : new byte[] {Caps}) {
                    box.Text = Sample;
                    int actual = await Move(modifier, key, taps);
                    string result = "VK " + modifier + "+" + key + " x" + taps + " moved to " + actual + ", expected " + expected;
                    if (actual != expected || box.Text != Sample)
                        failures.Add(result + (box.Text != Sample ? ", text became \"" + box.Text.Replace("\r\n", "|") + "\"" : ""));
                    box.Text = Sample;
                }
            }
        }
        // The keys keep their places on other layouts, where the semicolon key types something else.
        foreach (string id in new string[] {"0000040c", "00000419"}) {
            UseLayout(id);
            await FirstPress();
            for (int i = 0; i < directions.GetLength(0); i++) {
                int expected = await Move(directions[i,2], directions[i,1]);
                box.Text = Sample;
                int actual = await Move(Caps, directions[i,0]);
                if (actual != expected || box.Text != Sample)
                    failures.Add("Layout " + id + ", VK " + directions[i,0] + " moved to " + actual + ", expected " + expected);
                box.Text = Sample;
            }
        }
        UseLayout("00000409");
        if (failures.Count > 0) {
            foreach (string failure in failures) Trace(failure);
            throw new Exception(failures.Count + " of 48 cursor movements failed");
        }
        await Move(0, 74);
        if (box.Text != Sample.Insert(27, "j") || (GetKeyState(Caps) & 1) != 0) throw new Exception("Ordinary typing failed after navigation");
        Trace("All 48 cursor movements (single, repeated, French and Russian layouts) and ordinary typing passed");
    }
    [STAThread] static int Main(string[] args)
    {
        Application.Run(new WindowsCursor(args[0], args[1]));
        return Environment.ExitCode;
    }
}
