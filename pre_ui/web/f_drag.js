// Listener for web drag events -> Flutter

console.log("Drag listener initialized");

let timer = null;
let dragging = false;

let files = [];

window.addEventListener("dragover", (e) => {
    e.preventDefault();

    if (!dragging) {
        dragging = true;
        console.log("show overlay");

        window.dispatchEvent(new CustomEvent("flutter_dragstart", {
            detail: {
                dragging: true,
            }
        }));
    }

    clearTimeout(timer);

    timer = setTimeout(() => {
        dragging = false;
        console.log("hide overlay");

        window.dispatchEvent(new CustomEvent("flutter_dragend",{
            detail: {
                dragging: false,
            }
        }));
    }, 100);
});

window.addEventListener("drop", async (e) => {
    clearTimeout(timer);

    dragging = false;

    e.preventDefault();

    let _files = e.dataTransfer.files;

    console.log("Files dropped:", _files);

    let result = [];
    for (let i = 0; i < _files.length; i++) {
        let arrayBuffer = await _files[i].arrayBuffer();
        
        result.push({
            name: _files[i].name,
            size: _files[i].size,
            type: _files[i].type,
            data: new Uint8Array(arrayBuffer),
        });
    }

    window.dispatchEvent(new CustomEvent("flutter_drop", {
        detail: {
            files: result,
        }
    }));
});