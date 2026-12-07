export const en = {
  translation: {
    'slashMenu': {
      'title': "기존 작업 패키지 연결",
      'subtext': "단일 작업 패키지에 동적 링크 추가",
      'create': {
        'title': "새 작업 패키지 만들기",
        'subtext': "작업 패키지를 생성하여 여기에 연결"
      },
      'aliases': {
        'workpackage': "작업패키지",
        'work package': "작업 패키지",
        'wp': 'wp',
        'link': "링크",
        'create': "생성",
        'attribute': "속성"
      },
      'attribute': {
        'title': "작업 패키지 속성",
        'subtext': "실시간 속성 또는 사용자 정의 필드 삽입"
      }
    },
    'formattingToolbar': {
      'createWorkPackage': "작업 패키지 만들기"
    },
    'createWorkPackage': {
      'title': "새 작업 패키지 만들기",
      'close': "닫기",
      'cancel': "취소",
      'create': "만들기",
      'creating': "생성 중…",
      'selectPlaceholder': "선택해 주세요…",
      'searchPlaceholder': "입력하여 검색…",
      'loading': "로드 중…",
      'noResults': "결과 없음",
      'filterBy': "목록 필터링",
      'allValues': "모두",
      'favorites': "즐겨찾기",
      'clear': "지우기",
      'deselect': "선택 항목 제거",
      'removeValue': "{{value}} 제거",
      'openOptions': "옵션 표시",
      'closeOptions': "옵션 숨기기",
      'subjectPlaceholder': "여기에 제목 입력",
      'subjectClipped': "선택한 텍스트가 너무 길어 처음 {{limit}}자로 단축되었습니다.",
      'projectPlaceholder': "프로젝트 선택…",
      'loadFailed': "작업 패키지 양식을 로드할 수 없습니다: {{message}}",
      'notAllowed': "작업 패키지를 생성할 수 없습니다.",
      'validationFailed': "아래 강조 표시된 필드를 수정해 주세요.",
      'requiredField': "이 필드는 필수입니다.",
      'notANumber': "숫자를 입력해 주세요.",
      'notAWholeNumber': "소수점 구분 기호 없이 정수를 입력해 주세요.",
      'unsupportedField': "여기에서는 \"{{field}}\" 필드를 설정할 수 없습니다.",
      'unsupportedRequired': "이 작업 패키지에는 여기에서 설정할 수 없는 필드가 필요합니다.",
      'createInOpenProject': "OpenProject에서 생성"
    },
    'search': {
      'label': "기존 작업 패키지 연결",
      'placeholder': "작업 패키지 ID 또는 주제로 검색",
      'dropdownAriaLabel': "작업 패키지 검색 결과",
      'noResults': "결과 없음",
      'error': "오류가 발생했습니다. 콘텐츠를 로드할 수 없습니다.",
      'createWorkPackage': "새 작업 패키지 만들기"
    },
    'unavailableWorkPackage': {
      'loading': {
        'header': "로드 중",
        'message': "잠시 기다려 주세요."
      },
      'unauthorized': {
        'header': "연결된 작업 패키지 사용 불가",
        'message': "이 항목을 볼 수 있는 권한이 없습니다",
        'short_message': "작업 패키지 사용 불가: 권한 없음"
      },
      'error': {
        'header': "오류",
        'message': "작업 패키지를 불러올 수 없습니다",
        'short_message': "사용 불가: 오류"
      }
    },
    'options': {
      'openInNewTab': "새 탭에서 열기",
      'openWorkPackage': "{{id}} 열기",
      'changeSize': "크기 변경",
      'changeSizeAriaLabel': "크기 변경: {{size}}",
      'menuAriaLabel': "작업 패키지 {{id}}에 대한 옵션",
      'selectedAnnouncement': "{{description}}. 옵션을 열려면 Enter 키를 누르세요.",
      'remove': "제거",
      'removeAriaLabel': "작업 패키지 제거",
      'openAriaLabel': "새 탭에서 작업 패키지 {{id}} 열기",
      'inlineSizeLabel': "인라인 크기",
      'blockSizeLabel': "블록 크기",
      'chipAriaLabel': "작업 패키지 {{id}}",
      'idDash': "대시"
    },
    'preview': {
      'showAriaLabel': "작업 패키지 {{id}} 세부 정보 표시"
    },
    'sizes': {
      'xxs': {
        'label': "초소형",
        'desc': "식별자"
      },
      'xs': {
        'label': "컴팩트",
        'desc': "유형, 식별자, 주제"
      },
      's': {
        'label': "일반",
        'desc': "상태, 유형, 식별자, 주제"
      },
      'm': {
        'label': "컴팩트 카드",
        'desc': "상태, 유형, 식별자, 주제"
      },
      'l': {
        'label': "일반 카드",
        'desc': "식별자, 주제, 유형, 상태, 상위 항목, 프로젝트"
      },
      'xl': {
        'label': "전체 카드",
        'desc': "식별자, 주제, 유형, 상태, 상위 항목, 프로젝트, 설명"
      }
    },
    'hashMenu': {
      'typeToSearch': "입력하여 작업 패키지 검색…"
    },
    'spinner': {
      'ariaLabel': "로드 중"
    },
    'workPackageAttribute': {
      'missing': "{{attribute}} 사용 불가",
      'yes': "예",
      'no': "아니요",
      'days_one': "{{count}}일",
      'days_other': "{{count}}일",
      'display': {
        'label': "레이블",
        'value': "값",
        'both': "레이블 + 값"
      },
      'options': {
        'menuAriaLabel': "작업 패키지 {{id}}의 {{attribute}}에 대한 옵션",
        'removeAriaLabel': "작업 패키지 속성 제거",
        'selectedDescription': "작업 패키지 {{id}}의 {{attribute}}",
        'selectedValueDescription': "작업 패키지 {{id}}의 {{attribute}}: {{value}}"
      },
      'dialog': {
        'title': "작업 패키지 속성 삽입",
        'workPackage': "작업 패키지",
        'attribute': "특성",
        'attributePlaceholder': "속성 선택…",
        'attributeDisabled': "먼저 작업 패키지를 선택하세요",
        'attributeLoading': "속성 로드 중…",
        'attributeUnavailable': "속성 사용 불가",
        'loadFailed': "{{id}}의 속성을 로드할 수 없습니다.",
        'retry': "다시 시도",
        'prefilled': "마지막 선택 항목으로 미리 채워짐",
        'notAvailable': "{{id}}에서 \"{{attribute}}\" 속성을 사용할 수 없습니다. 다른 속성을 선택하세요.",
        'show': "표시",
        'preview': "미리 보기",
        'previewEmpty': "작업 패키지와 속성을 선택하세요",
        'insert': "삽입"
      }
    }
  }
};