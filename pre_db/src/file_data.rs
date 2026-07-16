#[derive(Debug, PartialEq, Eq)]
enum FileSide {
    Client, Server, Unknown
}
struct FileData {
    side: FileSide,
    modrith_id: String,
    path: String,
    ref_count: u16
}
impl FileData {
    pub fn new(side: FileSide, modrith_id: String, path: String) -> FileData {
        FileData { side, modrith_id, path, ref_count: 0 }
    }
    pub fn default() -> FileData {
        FileData { side: FileSide::Unknown, modrith_id: String::new(), path: String::new(), ref_count: 0 }
    }

    pub fn to_string(&self) -> String {
        format!("{}:{}:{}:{}", self.side, self.modrith_id, self.path, self.ref_count)
    }
    pub fn from_string(s: &str) -> Option<Self> {
        let parts: Vec<&str> = s.split(':').collect();
        if parts.len() == 4 {
            Some(FileData {
                side: match parts[0] {
                    "Client" => FileSide::Client,
                    "Server" => FileSide::Server,
                    _ => FileSide::Unknown,
                },
                modrith_id: parts[1].to_string(),
                path: parts[2].to_string(),
                ref_count: parts[3].parse().unwrap_or(0)
            })
        } else {
            None
        }
    }
}