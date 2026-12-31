using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace PrivateAIWorkstation {
    // The controller alone holds this anonymous, non-inheritable job handle.
    public sealed class SessionJob : IDisposable {
        [StructLayout(LayoutKind.Sequential)]
        struct Limits {
            public long ProcessTime, JobTime;
            public uint Flags;
            public UIntPtr MinWorkingSet, MaxWorkingSet;
            public uint ProcessLimit;
            public UIntPtr Affinity;
            public uint Priority, Scheduling;
            public ulong ReadOps, WriteOps, OtherOps, ReadBytes, WriteBytes, OtherBytes;
            public UIntPtr ProcessMemory, JobMemory, PeakProcessMemory, PeakJobMemory;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct Accounting {
            public long UserTime, KernelTime, PeriodUserTime, PeriodKernelTime;
            public uint PageFaults, TotalProcesses, ActiveProcesses, TerminatedProcesses;
        }

        [DllImport("kernel32.dll", SetLastError=true, EntryPoint="CreateJobObjectW")]
        static extern SafeFileHandle CreateJobObject(IntPtr attributes, IntPtr name);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool SetInformationJobObject(SafeFileHandle job, int kind, ref Limits info, int size);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool QueryInformationJobObject(SafeFileHandle job, int kind, out Accounting info, int size, IntPtr returned);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool AssignProcessToJobObject(SafeFileHandle job, SafeProcessHandle process);

        readonly SafeFileHandle handle;
        public SessionJob() {
            if (IntPtr.Size != 8) throw new PlatformNotSupportedException("64-bit PowerShell required.");
            handle = CreateJobObject(IntPtr.Zero, IntPtr.Zero);
            if (handle.IsInvalid) throw new Win32Exception();
            var limits = new Limits { Flags = 0x2000 }; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            if (!SetInformationJobObject(handle, 9, ref limits, Marshal.SizeOf<Limits>())) {
                var error = new Win32Exception();
                Dispose();
                throw error;
            }
        }

        public void Attach(Process process) {
            if (!AssignProcessToJobObject(handle, process.SafeHandle)) throw new Win32Exception();
        }

        public uint ActiveProcesses {
            get {
                Accounting info;
                if (!QueryInformationJobObject(handle, 1, out info, Marshal.SizeOf<Accounting>(), IntPtr.Zero))
                    throw new Win32Exception();
                return info.ActiveProcesses;
            }
        }

        public void Dispose() { handle.Dispose(); }
    }
}
