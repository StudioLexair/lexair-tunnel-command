//! Job Object de Windows (catalogo 1.5): los procesos de un comando quedan agrupados.
//! Al cerrar la pestaña (se suelta el JobGuard) el sistema mata todo el arbol de procesos.
use std::process::Child;

/// Mantiene viva la agrupacion. Al soltarla se cierran los procesos hijos que sigan vivos.
pub struct JobGuard {
    #[cfg(windows)]
    handle: windows_sys::Win32::Foundation::HANDLE,
}

#[cfg(windows)]
impl JobGuard {
    /// Agrupa el proceso recien creado. None si Windows no lo permite (el comando sigue igual).
    pub fn attach(child: &Child) -> Option<JobGuard> {
        use std::os::windows::io::AsRawHandle;
        use windows_sys::Win32::Foundation::{CloseHandle, HANDLE};
        use windows_sys::Win32::System::JobObjects::{
            AssignProcessToJobObject, CreateJobObjectW, JobObjectExtendedLimitInformation,
            SetInformationJobObject, JOBOBJECT_EXTENDED_LIMIT_INFORMATION, JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE,
        };
        // SAFETY: todas las llamadas usan punteros validos a estructuras de la API de Windows.
        unsafe {
            let job: HANDLE = CreateJobObjectW(std::ptr::null(), std::ptr::null());
            if job.is_null() {
                return None;
            }
            let mut info: JOBOBJECT_EXTENDED_LIMIT_INFORMATION = std::mem::zeroed();
            info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            let ok = SetInformationJobObject(
                job,
                JobObjectExtendedLimitInformation,
                &info as *const _ as *const std::ffi::c_void,
                std::mem::size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32,
            );
            if ok == 0 || AssignProcessToJobObject(job, child.as_raw_handle() as HANDLE) == 0 {
                CloseHandle(job);
                return None;
            }
            Some(JobGuard { handle: job })
        }
    }
}

#[cfg(windows)]
impl Drop for JobGuard {
    fn drop(&mut self) {
        // SAFETY: el handle se obtuvo de CreateJobObjectW y solo se cierra aqui.
        unsafe {
            windows_sys::Win32::Foundation::CloseHandle(self.handle);
        }
    }
}

#[cfg(not(windows))]
impl JobGuard {
    /// En otros sistemas (pruebas en Linux) no hay Job Objects.
    pub fn attach(_child: &Child) -> Option<JobGuard> {
        None
    }
}
