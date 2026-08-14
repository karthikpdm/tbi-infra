import { MdChevronRight } from 'react-icons/md';

type Props = {
  pathStack: string[];
  onNavigate: (x: string[]) => void;
  onExitCase: () => void;
};

const MAX_VISIBLE = 4;

type Crumb = {
  label: string;
  realIndex?: number; // ✅ undefined instead of null
};

export default function Breadcrumbs({
  pathStack,
  onNavigate,
  onExitCase,
}: Props) {
  const crumbs: Crumb[] = [{ label: 'Home', realIndex: -1 }];

  if (pathStack.length > MAX_VISIBLE) {
    crumbs.push(
      { label: pathStack[0], realIndex: 1 },
      { label: '...' }, // ✅ no realIndex at all
      {
        label: pathStack[pathStack.length - 2],
        realIndex: pathStack.length - 1,
      },
      {
        label: pathStack[pathStack.length - 1],
        realIndex: pathStack.length,
      }
    );
  } else {
    pathStack.forEach((segment, index) => {
      crumbs.push({
        label: segment,
        realIndex: index + 1,
      });
    });
  }

  return (
    <div className="breadcrumb">
      {crumbs.map((crumb, index) => {
        const isLast = index === crumbs.length - 1;
        const clickable =
          crumb.realIndex !== undefined && !isLast;

        return (
          <span key={index} className="breadcrumb-item">
            {index !== 0 && (
              <MdChevronRight className="breadcrumb-separator" />
            )}

            <span
              className={clickable ? 'breadcrumb-link' : ''}
              onClick={() => {
                if (!clickable) return;

                if (crumb.realIndex === -1) {
                  onExitCase();
                } else {
                  onNavigate(
                    pathStack.slice(0, crumb.realIndex)
                  );
                }
              }}
            >
              {crumb.label.replace('/', '')}
            </span>
          </span>
        );
      })}
    </div>
  );
}