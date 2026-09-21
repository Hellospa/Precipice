class UndoList<T> {
  List<T> items = [];
  int currentIndex = -1;

  UndoList();

  void add(T item) {
    if (currentIndex < items.length - 1) {
      items = items.sublist(0, currentIndex + 1);
    }
    items.add(item);
    currentIndex++;
  }

  void removeLast() {
    if (currentIndex > 0) {
      currentIndex--;
    }
  }

  void clearFrom(int index) {
    if (index < 0 || index > items.length) {
      throw RangeError('Index out of range');
    }
    if (index == items.length) {
      return;
    }
    items = items.sublist(0, index);
    currentIndex = index - 1;
  }

  void undo() {
    if (currentIndex >= 0) {
      currentIndex--;
    }
  }

  void redo() {
    if (currentIndex < items.length - 1) {
      currentIndex++;
    }
  }

  void cover() {
    clearFrom(currentIndex + 1);
  }

  T? getNow() {
    if (currentIndex >= 0 && currentIndex < items.length) {
      return items[currentIndex];
    }
    return null;
  }

  List<T> getHistory() {
    return items.sublist(0, currentIndex + 1);
  }
}
