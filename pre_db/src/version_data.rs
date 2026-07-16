#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CommandType {
    Add, // +
    Remove, // -
    Modify, // *
}

pub struct ChangedFile {
    ctype: CommandType,
    path: String
}
impl ChangedFile {
    pub fn new(ctype: CommandType, path: String) -> ChangedFile {
        ChangedFile { ctype, path }
    }

    pub fn to_string(&self) -> String {
        format!("{} {}", match self.ctype {
            CommandType::Add => "+",
            CommandType::Remove => "-",
            CommandType::Modify => "*",
        }, self.path)
    }
    pub fn from_string(s: &str) -> ChangedFile {
        let mut parts = s.split_whitespace();
        let ctype = match parts.next().unwrap() {
            "+" => CommandType::Add,
            "-" => CommandType::Remove,
            "*" => CommandType::Modify,
            _ => panic!("Invalid command type"),
        };
        let path = parts.next().unwrap().to_string();
        ChangedFile { ctype, path }
    }
}

pub struct VersionData {
    pub changed_files: Vec<ChangedFile>,
    pub version: String,
    pub parent_version: String,
}
impl VersionData {
    pub fn new(version: String, parent_version: String, changed_files: Vec<ChangedFile>) -> VersionData {
        VersionData { changed_files, version, parent_version }
    }
    pub fn to_string(&self) -> String {
        let mut result = format!("{}:{}:{}\n", self.version, self.parent_version, self.changed_files.len());
        for file in &self.changed_files {
            result.push_str(&file.to_string() + "\n");
        }
        result
    }
    pub fn from_string(s: &str) -> VersionData {
        let mut lines = s.lines();

        let header = lines.next().unwrap_or_default();
        let mut parts = header.split(':');
        let version = parts.next().unwrap_or_default().to_string();
        let parent_version = parts.next().unwrap_or_default().to_string();
        let count = parts
            .next()
            .unwrap_or_default()
            .trim()
            .parse::<usize>()
            .unwrap_or(0);

        let mut changed_files = Vec::new();
        for _ in 0..count {
            let line = lines.next().unwrap_or_default();
            if line.is_empty() {
                continue;
            }
            changed_files.push(ChangedFile::from_string(line));
        }

        VersionData::new(version, parent_version, changed_files)
    }
}